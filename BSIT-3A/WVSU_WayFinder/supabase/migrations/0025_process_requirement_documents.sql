-- Requirements can point at an attached file (a sample or template from process_documents).
-- Adds process_requirements.document_id, and updates the save and list functions to read and return it.
-- Requires 0021 (save and list functions) and 0024 (process_documents). Existing requirements stay unattached.
begin;

alter table public.process_requirements
  add column if not exists document_id uuid references public.process_documents(id) on delete set null;

create or replace function public.wayfinder_admin_list_processes(
  p_limit integer default 500,
  p_after_id text default null
)
returns table (
  id text,
  name text,
  summary text,
  before_you_start text,
  source text,
  status text,
  is_published boolean,
  requirements jsonb,
  steps jsonb, revision integer, archived boolean, updated_by text, updated_at timestamptz, verified_by text, verified_at timestamptz, published_once boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if public.is_wayfinder_admin() is not true then
    raise insufficient_privilege using message = 'Active WayFinder administrator access is required.';
  end if;

  return query
    select p.id, p.name, p.summary, p.before_you_start, p.source, p.status, p.is_published,
      coalesce((
        select jsonb_agg(jsonb_build_object('position', r.position, 'kind', r.kind, 'text', r.text, 'document_id', r.document_id) order by r.position)
        from public.process_requirements r
        where r.process_id = p.id
      ), '[]'::jsonb),
      coalesce((
        select jsonb_agg(jsonb_build_object(
          'position', s.position, 'title', s.title, 'action', s.action, 'office_place_id', s.office_place_id
        ) order by s.position)
        from public.process_steps s
        where s.process_id = p.id
      ), '[]'::jsonb)
      , p.revision, p.archived, p.updated_by, p.updated_at, p.verified_by, p.verified_at, p.published_once
    from public.processes p
    where p_after_id is null or p.id > p_after_id
    order by p.id
    limit least(greatest(coalesce(p_limit, 500), 1), 500);
end;
$$;



create or replace function public.wayfinder_admin_save_process(p_id text, p_revision integer, p_mode text, p_values jsonb)
returns text language plpgsql security definer set search_path='' as $$
declare old public.processes; item jsonb; n integer; actor text := auth.uid()::text;
begin
 if actor is null or public.is_wayfinder_admin() is not true then raise insufficient_privilege using message='Active administrator access required.'; end if;
 if p_mode not in ('draft','publish','archive') or p_mode is null then raise exception 'Invalid save mode.'; end if;
 if p_id is null or p_id !~ '^[a-zA-Z0-9_-]+$' then raise exception 'Invalid process ID.'; end if;
 perform pg_advisory_xact_lock(hashtext(p_id));
 select * into old from public.processes where id=p_id for update;
 if (old.id is null and p_revision is not null) or (old.id is not null and p_revision is distinct from old.revision) then raise exception 'This guide changed. Close the editor, refresh, and try again.'; end if;
 if p_mode='archive' then
   if old.id is null then raise exception 'Save a guide before archiving.'; end if;
   update public.processes set archived=true,is_published=false,revision=revision+1,updated_by=actor,updated_at=now() where id=p_id;
   return p_id;
 end if;
 if nullif(trim(p_values->>'name'),'') is null then raise exception 'Title is required.'; end if;
 if jsonb_typeof(p_values->'steps') is distinct from 'array' or jsonb_typeof(p_values->'requirements') is distinct from 'array' then raise exception 'Invalid steps or requirements.'; end if;
 if p_mode='publish' and (nullif(trim(p_values->>'source'),'') is null or jsonb_array_length(p_values->'steps')=0) then raise exception 'Publishing requires a source and at least one step.'; end if;
 for item in select value from jsonb_array_elements(p_values->'steps') loop
   if nullif(trim(item->>'title'),'') is null or nullif(trim(item->>'action'),'') is null then raise exception 'Each step needs a title and instructions.'; end if;
   if nullif(item->>'officePlaceId','') is not null and not exists(select 1 from public.places where id=item->>'officePlaceId' and kind='office' and (p_mode<>'publish' or status='verified')) then raise exception 'Choose an existing office; published guides require verified offices.'; end if;
 end loop;
 for item in select value from jsonb_array_elements(p_values->'requirements') loop
   if item->>'kind' not in ('document','note') or nullif(trim(item->>'text'),'') is null then raise exception 'Each requirement needs a type and text.'; end if;
   if item->>'kind'='document' and nullif(item->>'documentId','') is not null and not exists(select 1 from public.process_documents d where d.id=(item->>'documentId')::uuid and d.process_id=p_id) then raise exception 'The attached file must belong to this guide. Upload it again.'; end if;
 end loop;
 -- Progress uses step positions. Preserve the identity/order of previously published steps.
 if old.published_once and (
 (select coalesce(jsonb_agg(jsonb_build_array(s.title,s.office_place_id) order by s.position),'[]') from public.process_steps s where s.process_id=p_id)
 is distinct from
 (select coalesce(jsonb_agg(jsonb_build_array(v->>'title',nullif(v->>'officePlaceId','')) order by ord),'[]') from jsonb_array_elements(p_values->'steps') with ordinality x(v,ord))) then raise exception 'Published step titles, offices and order are locked to preserve student progress. Create a new guide for structural changes.'; end if;
 insert into public.processes(id,name) values(p_id,p_values->>'name') on conflict(id) do nothing;
 update public.processes set name=trim(p_values->>'name'),summary=p_values->>'summary',before_you_start=p_values->>'beforeYouStart',source=p_values->>'source',
 status=case when p_mode='publish' then 'verified' else 'unverified' end,is_published=p_mode='publish',archived=false,
 verified_by=case when p_mode='publish' then actor else old.verified_by end,verified_at=case when p_mode='publish' then now() else old.verified_at end,
 revision=revision+1,updated_by=actor,updated_at=now(),published_once=published_once or p_mode='publish' where id=p_id;
 delete from public.process_steps where process_id=p_id;
 insert into public.process_steps(process_id,position,title,action,office_place_id) select p_id,ord::integer,v->>'title',v->>'action',nullif(v->>'officePlaceId','') from jsonb_array_elements(p_values->'steps') with ordinality x(v,ord);
 delete from public.process_requirements where process_id=p_id;
 insert into public.process_requirements(process_id,position,kind,text,document_id) select p_id,ord::integer,v->>'kind',v->>'text',case when v->>'kind'='document' then nullif(v->>'documentId','')::uuid end from jsonb_array_elements(p_values->'requirements') with ordinality x(v,ord);
 return p_id;
end; $$;
revoke all on function public.wayfinder_admin_save_process(text,integer,text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.wayfinder_admin_save_process(text,integer,text,jsonb) to authenticated;


revoke all on function public.wayfinder_admin_list_processes(integer, text) from public, anon, authenticated, service_role;
grant execute on function public.wayfinder_admin_list_processes(integer, text) to authenticated;

notify pgrst, 'reload schema';
commit;
