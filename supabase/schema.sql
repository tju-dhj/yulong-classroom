-- Run once in a NEW Supabase project, using SQL Editor as postgres.
begin;
create schema yulong_private;
revoke all on schema yulong_private from public, anon, authenticated;
create table yulong_private.members (
 uid uuid primary key references auth.users(id) on delete cascade,
 group_no integer not null unique check(group_no between 0 and 20)
);
create table public.yulong_signal (
 id integer primary key check(id=1), stage integer not null check(stage between -1 and 3),
 epoch bigint not null default 0, revision bigint not null default 0
);
insert into public.yulong_signal values (1,-1,0,0);
alter table public.yulong_signal enable row level security;
revoke all on public.yulong_signal from public, anon, authenticated;
grant select on public.yulong_signal to authenticated;
create function public.yulong_is_member() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from yulong_private.members where uid=auth.uid());
$$;
revoke all on function public.yulong_is_member() from public,anon,authenticated;
grant execute on function public.yulong_is_member() to authenticated;
create policy member_signal on public.yulong_signal for select to authenticated using (public.yulong_is_member());
create table yulong_private.progress (
 group_no integer primary key check(group_no between 1 and 20),
 found jsonb not null default '[]', miss integer not null default 0,
 placed jsonb not null default '[]', attempts jsonb not null default '{"anc1":[],"anc2":[],"anc3":[],"anc4":[]}',
 seen timestamptz not null default now()
);
create function public.yulong_request(p_role text,p_action text,p_data jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 g integer; s public.yulong_signal%rowtype; r yulong_private.progress%rowtype;
 item text; cat text; expected text; hit boolean := false; result jsonb; n integer;
 cats constant jsonb := '{"anc1":"植物形","anc2":"几何形","anc3":"动物形","anc4":"动物形"}';
begin
 select group_no into g from yulong_private.members where uid=auth.uid();
 if g is null or p_role is distinct from (case when g=0 then 'teacher' else 'student' end) then
  raise exception '无权访问此课堂' using errcode='42501';
 end if;
 if p_action is null or p_action not in ('login','state','advance','reset','answer') then raise exception '未知操作'; end if;
 -- Serialize mutations with stage changes; reads and heartbeats use the same short lock.
 select * into s from public.yulong_signal where id=1 for update;
 if g=0 then
  if p_action='advance' then
   if (p_data->>'epoch')::bigint is distinct from s.epoch or (p_data->>'stage')::int is distinct from s.stage or s.stage>=3 then raise exception '关卡已更新'; end if;
   update public.yulong_signal set stage=stage+1,revision=revision+1 where id=1 returning * into s;
  elsif p_action='reset' then
   update yulong_private.progress set found='[]',miss=0,placed='[]',attempts='{"anc1":[],"anc2":[],"anc3":[],"anc4":[]}';
   update public.yulong_signal set stage=-1,epoch=epoch+1,revision=revision+1 where id=1 returning * into s;
  elsif p_action not in ('login','state') then raise exception '无权执行此操作' using errcode='42501'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('group',p.group_no,'found',p.found,'miss',p.miss,'placed',p.placed,'attempts',p.attempts,'online',p.seen>now()-interval '15 seconds') order by p.group_no),'[]'::jsonb) into result from yulong_private.progress p;
  return jsonb_build_object('stage',s.stage,'epoch',s.epoch,'revision',s.revision,'maxGroups',20,'groups',result);
 end if;
 if p_action not in ('login','state','answer') then raise exception '无权控制课堂' using errcode='42501'; end if;
 if p_action='login' and (p_data->>'group')::int is distinct from g then raise exception '组号与账号不匹配' using errcode='42501'; end if;
 if p_action in ('login','state') then
  insert into yulong_private.progress(group_no) values(g) on conflict(group_no) do update set seen=now();
 else
  if (p_data->>'epoch')::bigint is distinct from s.epoch or (p_data->>'stage')::int is distinct from s.stage then raise exception '关卡已更新'; end if;
  select * into r from yulong_private.progress where group_no=g;
  if not found then raise exception '请先登录'; end if;
  item:=p_data->>'item'; cat:=p_data->>'category';
  if s.stage=1 and p_data->>'kind'='seek' then
   if jsonb_typeof(p_data->'item') is distinct from 'number' or item is null or item !~ '^(-1|[0-5])$' then raise exception '无效区域'; end if;
   n:=item::int; hit:=n>=0;
   if n=-1 then r.miss:=r.miss+1;
   elsif not (r.found @> jsonb_build_array(n)) then r.found:=r.found || jsonb_build_array(n); end if;
  elsif s.stage=2 and p_data->>'kind'='class' then
   expected:=cats->>item;
   if expected is null or cat is null or cat not in ('植物形','几何形','动物形') then raise exception '无效分类'; end if;
   hit:=expected=cat;
   if not (r.placed @> jsonb_build_array(item)) then
    if jsonb_array_length(r.attempts->item)>=200 then raise exception '该题尝试次数已达上限'; end if;
    r.attempts:=jsonb_set(r.attempts,array[item],(r.attempts->item)||jsonb_build_array(cat));
    if hit then r.placed:=r.placed||jsonb_build_array(item); end if;
   end if;
  else raise exception '当前关卡不支持此操作'; end if;
  update yulong_private.progress set found=r.found,miss=r.miss,placed=r.placed,attempts=r.attempts,seen=now() where group_no=g;
  update public.yulong_signal set revision=revision+1 where id=1 returning * into s;
 end if;
 select jsonb_build_object('found',p.found,'miss',p.miss,'placed',p.placed,'attempts',p.attempts) into result from yulong_private.progress p where group_no=g;
 return jsonb_build_object('stage',s.stage,'epoch',s.epoch,'revision',s.revision,'group',g,'result',result,'correct',hit);
end;
$$;
revoke all on function public.yulong_request(text,text,jsonb) from public,anon,authenticated;
grant execute on function public.yulong_request(text,text,jsonb) to authenticated;
alter publication supabase_realtime add table public.yulong_signal;
commit;
