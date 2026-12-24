-- SalvageGuard AI cloud foundation
-- Uses the existing Garage Operations Supabase project.
-- Run this file in Supabase SQL Editor while signed in as project owner.
create extension if not exists pgcrypto;

create table if not exists public.sg_vehicles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  registration text not null,
  claim_number text not null,
  make text not null,
  model text not null,
  assessment_reference text,
  colour text,
  inspection_stage text not null default 'Awaiting inspection',
  inspector text,
  condition_notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, registration, claim_number)
);

create table if not exists public.sg_inspections (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vehicle_id uuid not null references public.sg_vehicles(id) on delete cascade,
  inspection_stage text not null,
  inspector_name text,
  inspector_reference text,
  notes text,
  captured_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create table if not exists public.sg_inspection_photos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vehicle_id uuid not null references public.sg_vehicles(id) on delete cascade,
  inspection_id uuid references public.sg_inspections(id) on delete set null,
  photo_angle text not null,
  storage_path text not null,
  original_file_name text,
  mime_type text,
  file_size bigint,
  captured_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create table if not exists public.sg_comparisons (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vehicle_id uuid not null references public.sg_vehicles(id) on delete cascade,
  baseline_photo_id uuid references public.sg_inspection_photos(id) on delete set null,
  followup_photo_id uuid references public.sg_inspection_photos(id) on delete set null,
  inspector_notes text not null default '',
  visible_difference_summary text,
  human_review_status text not null default 'Pending review',
  created_at timestamptz not null default now()
);

create table if not exists public.sg_audit_events (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  vehicle_id uuid references public.sg_vehicles(id) on delete set null,
  event_type text not null,
  entity_type text not null,
  entity_id text,
  event_details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists sg_vehicles_user_created_idx on public.sg_vehicles(user_id, created_at desc);
create index if not exists sg_inspections_vehicle_idx on public.sg_inspections(user_id, vehicle_id, captured_at desc);
create index if not exists sg_photos_vehicle_idx on public.sg_inspection_photos(user_id, vehicle_id, created_at desc);
create index if not exists sg_comparisons_vehicle_idx on public.sg_comparisons(user_id, vehicle_id, created_at desc);
create index if not exists sg_audit_vehicle_idx on public.sg_audit_events(user_id, vehicle_id, created_at desc);

alter table public.sg_vehicles enable row level security;
alter table public.sg_inspections enable row level security;
alter table public.sg_inspection_photos enable row level security;
alter table public.sg_comparisons enable row level security;
alter table public.sg_audit_events enable row level security;

drop policy if exists "sg_vehicles_select_own" on public.sg_vehicles;
create policy "sg_vehicles_select_own" on public.sg_vehicles for select to authenticated using (user_id = auth.uid());
drop policy if exists "sg_vehicles_insert_own" on public.sg_vehicles;
create policy "sg_vehicles_insert_own" on public.sg_vehicles for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "sg_vehicles_update_own" on public.sg_vehicles;
create policy "sg_vehicles_update_own" on public.sg_vehicles for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "sg_vehicles_delete_own" on public.sg_vehicles;
create policy "sg_vehicles_delete_own" on public.sg_vehicles for delete to authenticated using (user_id = auth.uid());

drop policy if exists "sg_inspections_all_own" on public.sg_inspections;
create policy "sg_inspections_all_own" on public.sg_inspections for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "sg_photos_all_own" on public.sg_inspection_photos;
create policy "sg_photos_all_own" on public.sg_inspection_photos for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "sg_comparisons_all_own" on public.sg_comparisons;
create policy "sg_comparisons_all_own" on public.sg_comparisons for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "sg_audit_select_own" on public.sg_audit_events;
create policy "sg_audit_select_own" on public.sg_audit_events for select to authenticated using (user_id = auth.uid());
drop policy if exists "sg_audit_insert_own" on public.sg_audit_events;
create policy "sg_audit_insert_own" on public.sg_audit_events for insert to authenticated with check (user_id = auth.uid());

grant select, insert, update, delete on public.sg_vehicles to authenticated;
grant select, insert, update, delete on public.sg_inspections to authenticated;
grant select, insert, update, delete on public.sg_inspection_photos to authenticated;
grant select, insert, update, delete on public.sg_comparisons to authenticated;
grant select, insert on public.sg_audit_events to authenticated;
grant usage, select on sequence public.sg_audit_events_id_seq to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('sg-inspection-evidence', 'sg-inspection-evidence', false, 12582912, array['image/jpeg','image/png','image/webp','image/heic'])
on conflict (id) do update set public = false, file_size_limit = 12582912, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "sg_evidence_read_own" on storage.objects;
create policy "sg_evidence_read_own" on storage.objects for select to authenticated
using (bucket_id = 'sg-inspection-evidence' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "sg_evidence_upload_own" on storage.objects;
create policy "sg_evidence_upload_own" on storage.objects for insert to authenticated
with check (bucket_id = 'sg-inspection-evidence' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "sg_evidence_update_own" on storage.objects;
create policy "sg_evidence_update_own" on storage.objects for update to authenticated
using (bucket_id = 'sg-inspection-evidence' and (storage.foldername(name))[1] = auth.uid()::text)
with check (bucket_id = 'sg-inspection-evidence' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "sg_evidence_delete_own" on storage.objects;
create policy "sg_evidence_delete_own" on storage.objects for delete to authenticated
using (bucket_id = 'sg-inspection-evidence' and (storage.foldername(name))[1] = auth.uid()::text);

-- Prevent edits/deletes to recorded audit events. Users can append their own events only.
create or replace function public.sg_reject_audit_mutation()
returns trigger language plpgsql as $$
begin
  raise exception 'SalvageGuard audit events cannot be edited or deleted';
end;
$$;
drop trigger if exists sg_audit_no_update on public.sg_audit_events;
create trigger sg_audit_no_update before update or delete on public.sg_audit_events
for each row execute function public.sg_reject_audit_mutation();
