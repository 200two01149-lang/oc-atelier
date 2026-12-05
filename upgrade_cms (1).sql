begin;
create table if not exists public.arcana_characters(id text primary key,name text not null,tag text not null,summary text not null,symbol text not null,profile text not null,line text not null,image text not null default '',position integer not null default 0);
create table if not exists public.arcana_text(key text primary key,value text not null);
create table if not exists public.arcana_cms_initialized(id integer primary key);
alter table public.arcana_cms_initialized enable row level security;
alter table public.arcana_characters enable row level security;
grant select on public.arcana_characters to anon, authenticated;
grant insert,update,delete on public.arcana_characters to authenticated;
drop policy if exists public_read on public.arcana_characters;
create policy public_read on public.arcana_characters for select to anon,authenticated using(true);
drop policy if exists staff_write on public.arcana_characters;
create policy staff_write on public.arcana_characters for all to authenticated using(public.is_notice_admin()) with check(public.is_notice_admin());
do $$ begin if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='arcana_characters') then alter publication supabase_realtime add table public.arcana_characters; end if; end $$;
alter table public.arcana_text enable row level security;
grant select on public.arcana_text to anon, authenticated;
grant insert,update,delete on public.arcana_text to authenticated;
drop policy if exists public_read on public.arcana_text;
create policy public_read on public.arcana_text for select to anon,authenticated using(true);
drop policy if exists staff_write on public.arcana_text;
create policy staff_write on public.arcana_text for all to authenticated using(public.is_notice_admin()) with check(public.is_notice_admin());
do $$ begin if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='arcana_text') then alter publication supabase_realtime add table public.arcana_text; end if; end $$;
insert into public.arcana_characters(id,name,tag,summary,symbol,profile,line,image,position) select * from (values ('seira','세이라','NO. 001 / Captain','현장팀 / 차분하고 신중한 성격','Ⅰ','NO. 001 / MAGIC USER
세이라
TEAM
현장팀
TYPE
마법 사용자
STATUS
활동 중
성격
— 차분하고 신중한 성격.
서사
— 캐릭터의 과거와 현재 목표를 이곳에 작성하세요.
특이사항
— 능력의 발동 조건, 대가, 습관 등을 작성하세요.
한마디
— “아직 밝혀지지 않은 기록이 많아.”','아직 밝혀지지 않은 기록이 많아.','',0),('azrael','Azrael','NO. 002 / UNKNOWN','무소속 · 세계인 / 행방불명 기록','Ⅱ','NO. 002 / AWAKENED
Azrael
AFFILIATION
무소속 · 세계인
TYPE
각성자
STATUS
행방불명
성격
— 상세 정보 미등록.
서사
— 세계관 속 행적과 개인 서사를 작성하세요.
특이사항
— 확인된 능력 및 미확인 정보를 구분해 기록하세요.
한마디
— “이곳에 어울리는 대사를 입력하세요.”','...','',1),('ajin','정아진','NO. 003 / UNKNOWN','현장팀 / 발랄하고 착한 성격','Ⅲ','NO. 003 / UNKNOWN
정아진
TEAM
현장팀
TYPE
미확인
STATUS
활동 중
성격
— 발랄하고 착한 성격.
서사
— 캐릭터의 과거와 주요 사건을 작성하세요.
특이사항
— 능력이나 행동에서 드러나는 특징을 작성하세요.
한마디
— “안녕! 오늘은 무슨 일이 있을까?”','안녕! 오늘은 무슨 일이 있을까?','',2),('lucivia','루시비아','NO. 004 / UNKNOWN','연구팀 / 추가 조사 필요','Ⅳ','NO. 004 / UNKNOWN
루시비아
TEAM
연구팀
TYPE
미확인
STATUS
조사 중
성격
— 상세 정보 미등록.
서사
— 캐릭터의 배경과 연구 분야를 작성하세요.
특이사항
— 추가 조사 필요.
한마디
— “이곳에 캐릭터의 대사를 입력하세요.”','이곳에 캐릭터의 대사를 입력하세요.','',3)) v where not exists(select 1 from public.arcana_cms_initialized where id=1) on conflict do nothing;
insert into public.arcana_cms_initialized values(1) on conflict do nothing;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('arcana-images','arcana-images',true,5242880,array['image/png','image/jpeg','image/webp','image/gif']) on conflict(id) do nothing;
drop policy if exists arcana_image_insert on storage.objects;
create policy arcana_image_insert on storage.objects for insert to authenticated with check(bucket_id='arcana-images' and public.is_notice_admin());
commit;
