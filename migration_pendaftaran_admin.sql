-- AL HUSNA PRO: pembayaran wajib, bukti transfer privat, dan pemeriksaan admin.
-- Jalankan SATU KALI di Supabase SQL Editor setelah schema.sql,
-- migration_kejuaraan.sql, dan migration_pendaftaran_multi.sql.

-- Relasi pembayaran ke pendaftaran.
alter table public.registrations
  add column if not exists payment_id uuid,
  add column if not exists admin_note text;

-- Lindungi status dan relasi pembayaran dari perubahan langsung oleh akun kontingen.
create or replace function public.protect_registration_status() returns trigger
language plpgsql as $$
begin
  if (new.status is distinct from old.status or new.payment_id is distinct from old.payment_id)
     and not public.is_admin()
     and current_user not in ('postgres','supabase_admin') then
    raise exception 'Only administrator or trusted payment workflow may change registration status/payment';
  end if;
  return new;
end; $$;

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  kontingen_id uuid not null references public.profiles(id) on delete cascade,
  championship_id uuid not null references public.championships(id) on delete restrict,
  amount numeric(14,2) not null check (amount >= 0),
  sender_name text not null,
  paid_at date,
  proof_path text not null,
  status text not null default 'pending' check (status in ('pending','verified','rejected')),
  admin_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.payments
  add column if not exists kontingen_id uuid references public.profiles(id) on delete cascade,
  add column if not exists championship_id uuid references public.championships(id) on delete restrict,
  add column if not exists amount numeric(14,2) not null default 0,
  add column if not exists sender_name text not null default '',
  add column if not exists paid_at date,
  add column if not exists proof_path text not null default '',
  add column if not exists status text not null default 'pending',
  add column if not exists admin_note text,
  add column if not exists created_at timestamptz not null default now(),
  add column if not exists updated_at timestamptz not null default now();

create index if not exists payments_kontingen_championship_idx
  on public.payments(kontingen_id, championship_id, created_at desc);
create index if not exists registrations_payment_id_idx
  on public.registrations(payment_id);

do $$ begin
  if not exists (select 1 from pg_constraint where conname='registrations_payment_id_fkey') then
    alter table public.registrations add constraint registrations_payment_id_fkey
      foreign key(payment_id) references public.payments(id) on delete set null;
  end if;
end $$;

alter table public.payments enable row level security;
drop policy if exists "payments owner or admin read" on public.payments;
create policy "payments owner or admin read" on public.payments
  for select to authenticated using (kontingen_id=auth.uid() or public.is_admin());
-- Kontingen hanya membaca pembayaran miliknya; admin dapat mengelola dan menghapus pembayaran.
drop policy if exists "payments admin manage" on public.payments;
create policy "payments admin manage" on public.payments
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
-- Penulisan kontingen hanya melalui RPC agar jumlah tagihan dan status tidak dapat dimanipulasi browser.
drop policy if exists "payments no direct write" on public.payments;

create or replace function public.submit_payment(
  p_championship uuid, p_proof text, p_sender text, p_paid date
) returns uuid
language plpgsql security definer set search_path=public as $$
declare
  v_uid uuid := auth.uid();
  v_amount numeric(14,2);
  v_payment uuid;
begin
  if v_uid is null then raise exception 'Silakan masuk terlebih dahulu.'; end if;
  if coalesce(trim(p_sender),'')='' then raise exception 'Nama pengirim wajib diisi.'; end if;
  if coalesce(p_proof,'') not like (v_uid::text || '/payments/%') then raise exception 'Bukti pembayaran tidak valid.'; end if;

  perform 1 from public.registrations
    where kontingen_id=v_uid and championship_id=p_championship
      and payment_id is null and status <> 'verified'
    for update;
  if not found then raise exception 'Tidak ada pendaftaran yang menunggu pembayaran.'; end if;

  select coalesce(sum(x.fee),0) into v_amount
  from (
    select coalesce(r.group_code::text,r.athlete_id::text) as bill_key,
      max(coalesce(nullif(c.competition_config->'fees'->>r.competition_category,'')::numeric,0)) as fee
    from public.registrations r
    join public.championships c on c.id=r.championship_id
    where r.kontingen_id=v_uid and r.championship_id=p_championship
      and r.payment_id is null and r.status <> 'verified'
    group by coalesce(r.group_code::text,r.athlete_id::text)
  ) x;
  if v_amount <= 0 then raise exception 'Biaya pendaftaran belum ditetapkan panitia.'; end if;

  insert into public.payments(kontingen_id,championship_id,amount,sender_name,paid_at,proof_path,status)
  values(v_uid,p_championship,v_amount,trim(p_sender),p_paid,p_proof,'pending') returning id into v_payment;
  update public.registrations set payment_id=v_payment,status='pending',admin_note=null
    where kontingen_id=v_uid and championship_id=p_championship
      and payment_id is null and status <> 'verified';
  return v_payment;
end; $$;

create or replace function public.resubmit_payment(
  p_payment uuid, p_proof text, p_sender text, p_paid date
) returns void
language plpgsql security definer set search_path=public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Silakan masuk terlebih dahulu.'; end if;
  if coalesce(trim(p_sender),'')='' then raise exception 'Nama pengirim wajib diisi.'; end if;
  if coalesce(p_proof,'') not like (v_uid::text || '/payments/%') then raise exception 'Bukti pembayaran tidak valid.'; end if;
  update public.payments set proof_path=p_proof,sender_name=trim(p_sender),paid_at=p_paid,
    status='pending',admin_note=null,updated_at=now()
    where id=p_payment and kontingen_id=v_uid and status='rejected';
  if not found then raise exception 'Pembayaran tidak ditemukan atau belum ditolak admin.'; end if;
  update public.registrations set status='pending',admin_note=null where payment_id=p_payment and kontingen_id=v_uid;
end; $$;

create or replace function public.review_payment(
  p_payment uuid, p_status text, p_note text default null
) returns void
language plpgsql security definer set search_path=public as $$
begin
  if not public.is_admin() then raise exception 'Hanya admin yang dapat memeriksa pembayaran.'; end if;
  if p_status not in ('verified','rejected') then raise exception 'Status pemeriksaan tidak valid.'; end if;
  update public.payments set status=p_status,admin_note=nullif(trim(p_note),''),updated_at=now()
    where id=p_payment;
  if not found then raise exception 'Data pembayaran tidak ditemukan.'; end if;
  update public.registrations set status=p_status,admin_note=nullif(trim(p_note),'')
    where payment_id=p_payment;
end; $$;

revoke all on function public.submit_payment(uuid,text,text,date) from public;
revoke all on function public.resubmit_payment(uuid,text,text,date) from public;
revoke all on function public.review_payment(uuid,text,text) from public;
grant execute on function public.submit_payment(uuid,text,text,date) to authenticated;
grant execute on function public.resubmit_payment(uuid,text,text,date) to authenticated;
grant execute on function public.review_payment(uuid,text,text) to authenticated;

-- Bucket private-files harus tetap private. Policy schema.sql mengizinkan pemilik
-- mengunggah ke folder UID sendiri dan admin membaca file melalui signed URL.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('private-files','private-files',false,8388608,array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict(id) do update set public=false,file_size_limit=8388608,allowed_mime_types=excluded.allowed_mime_types;
