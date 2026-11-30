create or replace function public.bl_rankings107(p_sort text)
returns table(nickname text,country text,total bigint,hardest jsonb,public_id uuid)
language sql stable security definer set search_path='' as $$
 select r.nickname,r.country,r.total,r.hardest,case when p.visible then p.public_id else null end
 from public.launcher_ranked_profiles r left join bl_private92.profiles p on p.player_id=r.player_id
 order by case when p_sort='hardest' then coalesce((r.hardest->>'stars')::numeric,0) end desc nulls last,
 case when p_sort='hardest' then coalesce((r.hardest->>'notes')::numeric,0) end desc nulls last,
 case when p_sort='hardest' then coalesce((r.hardest->>'score')::numeric,0) end desc nulls last,
 r.total desc,r.nickname,r.player_id limit 100;
$$;
revoke all on function public.bl_rankings107(text) from public,anon,authenticated;
grant execute on function public.bl_rankings107(text) to anon,authenticated;
notify pgrst,'reload schema';