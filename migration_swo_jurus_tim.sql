-- AL HUSNA PRO: SWO bertingkat, identitas tim kontingen, dan pilihan model jurus Tapak Suci.
-- Jalankan SATU KALI di Supabase SQL Editor setelah migration_pendaftaran_admin.sql.

alter table public.registrations
  add column if not exists team_number integer not null default 1,
  add column if not exists team_name text,
  add column if not exists jurus_model text;

do $$ begin
  if not exists (select 1 from pg_constraint where conname='registrations_team_number_positive') then
    alter table public.registrations add constraint registrations_team_number_positive check (team_number >= 1);
  end if;
end $$;

create index if not exists registrations_kontingen_championship_team_idx
  on public.registrations(kontingen_id, championship_id, team_number);

alter table public.payments
  add column if not exists swo_amount numeric(14,2) not null default 0;

-- SWO ditentukan di server dari competition_config, bukan dari angka yang dikirim browser.
-- SWO hanya ditagihkan satu kali untuk tiap nomor tim dalam satu kejuaraan.
create or replace function public.submit_payment(
  p_championship uuid, p_proof text, p_sender text, p_paid date
) returns uuid
language plpgsql security definer set search_path=public as $$
declare
  v_uid uuid := auth.uid();
  v_amount numeric(14,2);
  v_swo numeric(14,2);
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

  select coalesce(sum(case when t.team_number=1
    then coalesce(nullif(c.competition_config->>'swo_fee_first','')::numeric,0)
    else coalesce(nullif(c.competition_config->>'swo_fee_additional','')::numeric,0)
    end),0)
  into v_swo
  from (
    select distinct coalesce(r.team_number,1) as team_number
    from public.registrations r
    where r.kontingen_id=v_uid and r.championship_id=p_championship
      and r.payment_id is null and r.status <> 'verified'
      and not exists (
        select 1 from public.registrations old
        where old.kontingen_id=v_uid and old.championship_id=p_championship
          and coalesce(old.team_number,1)=coalesce(r.team_number,1)
          and old.payment_id is not null
      )
  ) t
  join public.championships c on c.id=p_championship;

  if v_amount + v_swo <= 0 then raise exception 'Biaya pertandingan dan SWO belum ditetapkan panitia.'; end if;

  insert into public.payments(kontingen_id,championship_id,amount,swo_amount,sender_name,paid_at,proof_path,status)
  values(v_uid,p_championship,v_amount+v_swo,v_swo,trim(p_sender),p_paid,p_proof,'pending') returning id into v_payment;

  update public.registrations set payment_id=v_payment,status='pending',admin_note=null
    where kontingen_id=v_uid and championship_id=p_championship
      and payment_id is null and status <> 'verified';
  return v_payment;
end; $$;

revoke all on function public.submit_payment(uuid,text,text,date) from public;
grant execute on function public.submit_payment(uuid,text,text,date) to authenticated;

-- Memastikan hanya admin yang dapat mengubah konfigurasi status pembayaran tetap berlaku
-- melalui function review_payment yang sudah dibuat pada migration sebelumnya.
