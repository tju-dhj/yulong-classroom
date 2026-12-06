-- Run AFTER creating 21 confirmed Auth users (see README).
-- Adjust addresses here AND docs/config.js if using another domain.
begin;
insert into yulong_private.members(uid,group_no)
select id,0 from auth.users where lower(email)='teacher@yulong.example.com';
insert into yulong_private.members(uid,group_no)
select u.id,n from generate_series(1,20) n
join auth.users u on lower(u.email)='group'||lpad(n::text,2,'0')||'@yulong.example.com';
do $$ begin
 if (select count(*) from yulong_private.members)<>21 then raise exception '必须先创建全部21个账号'; end if;
end $$;
commit;
