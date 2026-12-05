begin;

-- 캐릭터 프로필 전용 이미지
alter table public.arcana_characters
add column if not exists profile_image text default '';

-- 신청서 수정 횟수
alter table public.arcana_applications
add column if not exists revision integer not null default 0;

grant select(revision)
on public.arcana_applications to authenticated;

-- 문의 사진 첨부
alter table public.inquiries
add column if not exists image text not null default '';

grant select(image)
on public.inquiries to authenticated;

-- 관리진 신청서 및 문의 삭제 권한
grant delete on public.inquiries,
public.arcana_applications to authenticated;

drop policy if exists staff_delete
on public.inquiries;

create policy staff_delete
on public.inquiries
for delete to authenticated
using(public.is_notice_admin());

drop policy if exists staff_delete
on public.arcana_applications;

create policy staff_delete
on public.arcana_applications
for delete to authenticated
using(public.is_notice_admin());

-- 문의 제출 및 짧은 조회 코드
create or replace function public.submit_inquiry(
    p_code text,
    p_name text,
    p_title text,
    p_body text
)
returns void
language plpgsql
security definer
set search_path=''
as $$
begin
    if p_code is null
    or p_code !~ '^([a-f0-9]{64}|[A-Za-z0-9_-]{16})$'
    or coalesce(length(trim(p_name)),0) not between 1 and 80
    or coalesce(length(trim(p_title)),0) not between 1 and 160
    or coalesce(length(trim(p_body)),0) not between 1 and 10000
    then
        raise exception 'Invalid input';
    end if;

    insert into public.inquiries(
        code_hash,name,title,body
    )
    values(
        encode(sha256(convert_to(p_code,'UTF8')),'hex'),
        p_name,p_title,p_body
    );
end;
$$;

-- 문의 사진 첨부 제출
create or replace function public.submit_inquiry_photo(
    p_code text,
    p_name text,
    p_title text,
    p_body text,
    p_image text
)
returns void
language plpgsql
security definer
set search_path=''
as $$
begin
    if coalesce(length(p_image),0)>1400000
    or (
        coalesce(p_image,'')<>''
        and p_image !~ '^data:image/(png|jpeg|webp|gif);base64,[A-Za-z0-9+/=]+$'
    )
    then
        raise exception 'Invalid image';
    end if;

    perform public.submit_inquiry(
        p_code,p_name,p_title,p_body
    );

    update public.inquiries
    set image=coalesce(p_image,'')
    where code_hash=
    encode(sha256(convert_to(p_code,'UTF8')),'hex');
end;
$$;

-- 비공개 문의 조회
create or replace function public.lookup_inquiry(
    p_code text
)
returns table(
    title text,
    body text,
    reply text
)
language sql
stable
security definer
set search_path=''
as $$
    select i.title,i.body,i.reply
    from public.inquiries i
    where p_code ~ '^([a-f0-9]{64}|[A-Za-z0-9_-]{16})$'
    and i.code_hash=
    encode(sha256(convert_to(p_code,'UTF8')),'hex')
$$;

-- 캐릭터 신청서 조회
create or replace function public.lookup_application(
    p_code text
)
returns table(
    name text,
    status text,
    reply text
)
language sql
stable
security definer
set search_path=''
as $$
    select a.name,a.status,a.reply
    from public.arcana_applications a
    where p_code ~ '^([a-f0-9]{64}|[A-Za-z0-9_-]{16})$'
    and a.code_hash=
    encode(sha256(convert_to(p_code,'UTF8')),'hex')
$$;

-- 캐릭터 신청서 신규 제출 및 수정
create or replace function public.save_application_v2(
    p_code text,
    p_nickname text,
    p_name text,
    p_profile text,
    p_image text,
    p_edit boolean
)
returns void
language plpgsql
security definer
set search_path=''
as $$
declare
    h text;
begin
    if p_code is null
    or p_code !~ '^([a-f0-9]{64}|[A-Za-z0-9_-]{16})$'
    or coalesce(length(trim(p_nickname)),0) not between 1 and 80
    or coalesce(length(trim(p_name)),0) not between 1 and 100
    or coalesce(length(trim(p_profile)),0) not between 1 and 10000
    or coalesce(length(p_image),0)>1400000
    or (
        coalesce(p_image,'')<>''
        and p_image !~ '^data:image/(png|jpeg|webp|gif);base64,[A-Za-z0-9+/=]+$'
    )
    then
        raise exception 'Invalid input';
    end if;

    h:=encode(
        sha256(convert_to(p_code,'UTF8')),
        'hex'
    );

    if p_edit then

        update public.arcana_applications
        set
            name=p_name,
            profile=p_profile,
            image=coalesce(nullif(p_image,''),image),
            revision=revision+1,
            status='대기',
            reply=null
        where code_hash=h
        and nickname=p_nickname;

        if not found then
            raise exception 'Code or nickname mismatch';
        end if;

    else

        insert into public.arcana_applications(
            code_hash,
            nickname,
            name,
            profile,
            image
        )
        values(
            h,
            p_nickname,
            p_name,
            p_profile,
            coalesce(p_image,'')
        );

    end if;
end;
$$;

-- 관리진 신청서 승인 및 반려
create or replace function public.review_application(
    p_id bigint,
    p_status text,
    p_reply text
)
returns void
language plpgsql
security definer
set search_path=''
as $$
declare
    a public.arcana_applications%rowtype;
begin
    if not public.is_notice_admin()
    or p_status not in ('대기','승인','반려')
    then
        raise exception 'Denied';
    end if;

    select * into a
    from public.arcana_applications
    where id=p_id
    for update;

    if not found then
        raise exception 'Not found';
    end if;

    update public.arcana_applications
    set status=p_status,
        reply=p_reply
    where id=p_id;

    if p_status='승인' then

        insert into public.arcana_characters(
            id,
            name,
            tag,
            summary,
            symbol,
            profile,
            line,
            image,
            position
        )
        values(
            'application-'||a.id,
            a.name,
            'APPROVED',
            '승인된 캐릭터',
            '✳',
            a.profile,
            '',
            a.image,
            999
        )
        on conflict(id)
        do update set
            name=excluded.name,
            profile=excluded.profile,
            image=excluded.image;

    end if;
end;
$$;

-- 비공개 데이터 접근 권한 설정
revoke all on function
public.submit_inquiry(text,text,text,text)
from public;

revoke all on function
public.submit_inquiry_photo(text,text,text,text,text)
from public;

revoke all on function
public.lookup_inquiry(text)
from public;

revoke all on function
public.lookup_application(text)
from public;

revoke all on function
public.save_application_v2(text,text,text,text,text,boolean)
from public;

revoke all on function
public.review_application(bigint,text,text)
from public;

grant execute on function
public.submit_inquiry(text,text,text,text)
to anon,authenticated;

grant execute on function
public.submit_inquiry_photo(text,text,text,text,text)
to anon,authenticated;

grant execute on function
public.lookup_inquiry(text)
to anon,authenticated;

grant execute on function
public.lookup_application(text)
to anon,authenticated;

grant execute on function
public.save_application_v2(text,text,text,text,text,boolean)
to anon,authenticated;

grant execute on function
public.review_application(bigint,text,text)
to authenticated;

-- 데이터베이스 스키마 갱신
notify pgrst, 'reload schema';

commit;
