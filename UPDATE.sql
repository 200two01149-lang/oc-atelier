begin;
create or replace function public.submit_inquiry(p_code text,p_name text,p_title text,p_body text) returns void language plpgsql security definer set search_path='' as $$ begin
if p_code is null or p_code !~ '^([a-f0-9]{64}|[A-Za-z0-9_-]{16})$' or coalesce(length(trim(p_name)),0) not between 1 and 80 or coalesce(length(trim(p_title)),0) not between 1 and 160 or coalesce(length(trim(p_body)),0) not between 1 and 10000 then raise exception 'Invalid input'; end if;
insert into public.inquiries(code_hash,name,title,body) values(encode(sha256(convert_to(p_code,'UTF8')),'hex'),p_name,p_title,p_body); end $$;
create or replace function public.lookup_inquiry(p_code text) returns table(title text,body text,reply text) language sql stable security definer set search_path='' as $$ select i.title,i.body,i.reply from public.inquiries i where p_code ~ '^([a-f0-9]{64}|[A-Za-z0-9_-]{16})$' and i.code_hash=encode(sha256(convert_to(p_code,'UTF8')),'hex') $$;
create or replace function public.lookup_application(p_code text) returns table(name text,status text,reply text) language sql stable security definer set search_path='' as $$ select a.name,a.status,a.reply from public.arcana_applications a where p_code ~ '^([a-f0-9]{64}|[A-Za-z0-9_-]{16})$' and a.code_hash=encode(sha256(convert_to(p_code,'UTF8')),'hex') $$;
create or replace function public.review_application(p_id bigint,p_status text,p_reply text) returns void language plpgsql security definer set search_path='' as $$ declare a public.arcana_applications%rowtype; begin
if not public.is_notice_admin() or p_status not in ('대기','승인','반려') then raise exception 'Denied'; end if;
select * into a from public.arcana_applications where id=p_id for update; if not found then raise exception 'Not found'; end if;
update public.arcana_applications set status=p_status,reply=p_reply where id=p_id;
if p_status='승인' then insert into public.arcana_characters(id,name,tag,summary,symbol,profile,line,image,position) values('application-'||a.id,a.name,'APPROVED','승인된 캐릭터','✳',a.profile,'',a.image,999) on conflict(id) do update set name=excluded.name,profile=excluded.profile,image=excluded.image; end if; end $$;
alter table public.arcana_applications add column if not exists revision integer not null default 0;
grant select(revision) on public.arcana_applications to authenticated;
create or replace function public.save_application_v2(p_code text,p_nickname text,p_name text,p_profile text,p_image text,p_edit boolean) returns void language plpgsql security definer set search_path='' as $$
declare h text; begin
if p_code is null or p_code !~ '^([a-f0-9]{64}|[A-Za-z0-9_-]{16})$' or coalesce(length(trim(p_nickname)),0) not between 1 and 80 or coalesce(length(trim(p_name)),0) not between 1 and 100 or coalesce(length(trim(p_profile)),0) not between 1 and 10000 or coalesce(length(p_image),0)>1400000 or (coalesce(p_image,'')<>'' and p_image !~ '^data:image/(png|jpeg|webp|gif);base64,[A-Za-z0-9+/=]+$') then raise exception 'Invalid input'; end if;
h:=encode(sha256(convert_to(p_code,'UTF8')),'hex');
if p_edit then update public.arcana_applications set name=p_name,profile=p_profile,image=coalesce(nullif(p_image,''),image),revision=revision+1,status='대기',reply=null where code_hash=h and nickname=p_nickname; if not found then raise exception 'Code or nickname mismatch'; end if;
else insert into public.arcana_applications(code_hash,nickname,name,profile,image) values(h,p_nickname,p_name,p_profile,coalesce(p_image,'')); end if;
end $$;
revoke all on function public.save_application_v2(text,text,text,text,text,boolean) from public;
grant execute on function public.save_application_v2(text,text,text,text,text,boolean) to anon,authenticated;
commit;
