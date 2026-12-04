begin;
create table public.wayfinder_audit_log (
 id bigint generated always as identity primary key,
 occurred_at timestamptz not null default clock_timestamp(),
 actor_id uuid,
 actor_label text not null,
 entity text not null,
 record_id text not null,
 record_label text not null,
 action text not null,
 before_data jsonb,
 after_data jsonb,
 transaction_id bigint not null default txid_current()
);
create index on public.wayfinder_audit_log(entity,id desc);
create index on public.wayfinder_audit_log(actor_id,id desc);
alter table public.wayfinder_audit_log enable row level security;
revoke all on public.wayfinder_audit_log from public,anon,authenticated,service_role;
revoke all on sequence public.wayfinder_audit_log_id_seq from public,anon,authenticated,service_role;

create function public.wayfinder_capture_audit() returns trigger
language plpgsql security definer set search_path='' as $$
declare b jsonb; a jsonb; r jsonb; actor uuid := auth.uid(); who text; verb text; rid text;
begin
 b := case when TG_OP='INSERT' then null else to_jsonb(old) end;
 a := case when TG_OP='DELETE' then null else to_jsonb(new) end;
 -- Never retain credentials, tokens, authentication metadata or student personal data.
 if TG_TABLE_SCHEMA='auth' then
   b := jsonb_build_object('id',b->'id','email',b->'email'); a := null;
 end if;
 if TG_OP='UPDATE' and (a - 'updated_at') is not distinct from (b - 'updated_at') then return new; end if;
 r := coalesce(a,b);
 rid := coalesce(r->>'id',r->>'process_id',r->>'user_id','unknown');
 if r ? 'process_id' then rid := (r->>'process_id') || ':' || (r->>'position'); end if;
 select coalesce(to_jsonb(u)->>'email',u.id::text) into who from auth.users u where u.id=actor;
 verb := case TG_OP when 'INSERT' then 'created' when 'DELETE' then 'deleted' else 'updated' end;
 if TG_OP='UPDATE' then
   if (a->>'archived'='true' and b->>'archived' is distinct from 'true') or (a->>'status'='archived' and b->>'status' is distinct from 'archived') then verb:='archived';
   elsif (a->>'is_published'='true' and b->>'is_published' is distinct from 'true') or (a->>'status'='verified' and b->>'status' is distinct from 'verified') then verb:='published';
   elsif (b->>'is_published'='true' and a->>'is_published'='false') or (b->>'status'='verified' and a->>'status'='unverified') then verb:='unpublished'; end if;
 end if;
 insert into public.wayfinder_audit_log(actor_id,actor_label,entity,record_id,record_label,action,before_data,after_data)
 values(actor,coalesce(who,actor::text,'System / database'),TG_TABLE_NAME,rid,coalesce(r->>'name',r->>'full_name',r->>'title',r->>'email',rid),verb,b,a);
 if TG_OP='DELETE' then return old; end if;
 return new;
end; $$;
revoke all on function public.wayfinder_capture_audit() from public,anon,authenticated,service_role;
do $$ declare t text; begin
 foreach t in array array['places','faculty_directory','processes','process_requirements','process_steps','wayfinder_admins'] loop
 execute format('create trigger wayfinder_audit after insert or update or delete on public.%I for each row execute function public.wayfinder_capture_audit()',t);
 end loop;
end $$;
create trigger wayfinder_account_delete_audit after delete on auth.users for each row execute function public.wayfinder_capture_audit();

create function public.wayfinder_admin_audit(p_before bigint default null,p_query text default '',p_entity text default '',p_action text default '')
returns table(id text,occurred_at timestamptz,actor_id uuid,actor_label text,entity text,record_id text,record_label text,action text,before_data jsonb,after_data jsonb,transaction_id text)
language plpgsql stable security definer set search_path='' as $$
begin
 if public.is_wayfinder_admin() is not true then raise insufficient_privilege using message='Active administrator access required.'; end if;
 return query select l.id::text,l.occurred_at,l.actor_id,l.actor_label,l.entity,l.record_id,l.record_label,l.action,l.before_data,l.after_data,l.transaction_id::text
 from public.wayfinder_audit_log l
 where (p_before is null or l.id<p_before) and (coalesce(p_entity,'')='' or l.entity=p_entity) and (coalesce(p_action,'')='' or l.action=p_action)
 and (coalesce(p_query,'')='' or strpos(lower(l.record_label || ' ' || l.record_id || ' ' || l.actor_label),lower(p_query))>0)
 order by l.id desc limit 50;
end; $$;
revoke all on function public.wayfinder_admin_audit(bigint,text,text,text) from public,anon,authenticated,service_role;
grant execute on function public.wayfinder_admin_audit(bigint,text,text,text) to authenticated;
notify pgrst,'reload schema';
commit;
