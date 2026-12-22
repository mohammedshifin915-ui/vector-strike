-- VECTOR STRIKE — Storage Bucket & Policies for Player Avatars
-- Storage upsert requires INSERT + SELECT + UPDATE policies.

insert into storage.buckets (id, name, public)
values ('vs-avatars', 'vs-avatars', false)
on conflict (id) do nothing;

create policy "Players can view avatar objects"
    on storage.objects for select
    to authenticated
    using (bucket_id = 'vs-avatars');

create policy "Players can upload own avatar"
    on storage.objects for insert
    to authenticated
    with check (
        bucket_id = 'vs-avatars'
        and (storage.foldername(name))[1] = (select auth.uid())::text
    );

create policy "Players can update own avatar"
    on storage.objects for update
    to authenticated
    using (
        bucket_id = 'vs-avatars'
        and (storage.foldername(name))[1] = (select auth.uid())::text
    )
    with check (
        bucket_id = 'vs-avatars'
        and (storage.foldername(name))[1] = (select auth.uid())::text
    );
