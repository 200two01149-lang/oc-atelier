alter table public.arcana_characters add column if not exists profile_image text default '';
notify pgrst, 'reload schema';
