-- One lost & found post or breeding listing in full, for the admin portal: everything the poster
-- wrote, sightings others added, and the reports about it.
create or replace function public.admin_post(p_kind text, p_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare j jsonb;
begin
  perform public._admin();
  if p_kind = 'lost' then
    select jsonb_build_object(
      'id', l.id, 'kind', l.kind, 'name', l.name, 'species', l.species, 'breed', l.looks, 'area', l.area,
      'description', l.description, 'phone', l.phone, 'status', l.status, 'photo', l.photo, 'avatar_id', l.avatar_id,
      'lat', l.lat, 'lng', l.lng, 'created_at', l.created_at, 'updated_at', l.updated_at,
      'user_id', l.user_id, 'user_name', coalesce(nullif(public._name(l.user_id), ''), l.poster_name), 'username', p.username,
      'sightings', coalesce((select jsonb_agg(jsonb_build_object('by', coalesce(nullif(public._name(s.user_id), ''), s.by_name), 'user_id', s.user_id, 'text', s.text, 'at', s.created_at) order by s.created_at desc)
        from public.lost_found_sightings s where s.report_id = l.id), '[]'::jsonb))
    into j from public.lost_found l left join public.profiles p on p.id = l.user_id where l.id = p_id;
  elsif p_kind = 'breed' then
    select jsonb_build_object(
      'id', b.id, 'kind', 'breed', 'name', b.name, 'species', b.species, 'breed', b.breed, 'sex', b.sex, 'age_years', b.age_years,
      'description', b.note, 'traits', to_jsonb(b.traits), 'avatar_id', b.avatar_id, 'lat', b.lat, 'lng', b.lng,
      'created_at', b.created_at, 'updated_at', b.updated_at,
      'user_id', b.user_id, 'user_name', coalesce(nullif(public._name(b.user_id), ''), b.poster_name), 'username', p.username,
      'sightings', '[]'::jsonb)
    into j from public.breed_listings b left join public.profiles p on p.id = b.user_id where b.id = p_id;
  else
    raise exception 'Unknown kind of post';
  end if;
  if j is null then raise exception 'This post was removed'; end if;
  return j || jsonb_build_object('reports', coalesce((
    select jsonb_agg(jsonb_build_object('reason', r.reason, 'note', r.note, 'by', coalesce(public._name(r.reporter_id), ''), 'status', r.status, 'at', r.created_at) order by r.created_at desc)
    from public.reports r where r.kind = p_kind and r.ref = p_id::text), '[]'::jsonb));
end $$;
revoke all on function public.admin_post(text, uuid) from public, anon;
grant execute on function public.admin_post(text, uuid) to authenticated;
