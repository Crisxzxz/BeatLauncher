create table if not exists bl_private92.profiles (
 player_id uuid primary key references auth.users(id) on delete cascade,
 nickname text not null check(nickname ~ '^[A-Za-z0-9_ -]{3,20}$'),
 visible boolean not null default true
);
alter table bl_private92.profiles enable row level security;
revoke all on bl_private92.profiles from public,anon,authenticated;
create or replace function public.bl_profile_save92(p_nick text,p_visible boolean) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_nick is null or p_nick !~ '^[A-Za-z0-9_ -]{3,20}$' or p_nick !~ '[A-Za-z0-9]' or regexp_replace(translate(lower(p_nick),'013457','oieast'),'[^a-z]','','g') ~ '(fuck|shit|bitch|puta|puto|mierda|nazi)' then raise exception 'Invalid nickname'; end if;
 insert into bl_private92.profiles values(auth.uid(),p_nick,coalesce(p_visible,false)) on conflict(player_id) do update set nickname=excluded.nickname,visible=excluded.visible;
end $$;
create or replace function public.bl_profile_me92() returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('nickname',p.nickname,'visible',p.visible,'rank',(select jsonb_build_object('nickname',r.nickname,'country',r.country,'total',r.total,'hardest',r.hardest) from public.launcher_ranked_profiles r where r.player_id=auth.uid())) from bl_private92.profiles p where p.player_id=auth.uid();
$$;
create or replace function public.bl_profile_directory92(p_query text) returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(q)),'[]'::jsonb) from (
 select p.nickname,count(r.run_id) plays,coalesce(sum(r.seconds),0) seconds,coalesce(round(avg(r.accuracy),2),0) accuracy,coalesce(max(r.score),0) best,coalesce(max(r.combo),0) combo,coalesce(sum(10+floor(r.score/10000.0)+least(60,floor(r.seconds/10.0))),0) xp
 from bl_private92.profiles p left join public.launcher_runs92 r on r.player_id=p.player_id
 where auth.uid() is not null and p.visible and (coalesce(p_query,'')='' or strpos(lower(p.nickname),lower(left(p_query,20)))>0)
 group by p.player_id,p.nickname order by xp desc,p.nickname limit 30
 ) q;
$$;
create or replace function public.bl_rank_me92() returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('nickname',nickname,'country',country,'total',total,'hardest',hardest) from public.launcher_ranked_profiles where player_id=auth.uid();
$$;
revoke all on function public.bl_profile_save92(text,boolean),public.bl_profile_me92(),public.bl_profile_directory92(text),public.bl_rank_me92() from public,anon;
grant execute on function public.bl_profile_save92(text,boolean),public.bl_profile_me92(),public.bl_profile_directory92(text),public.bl_rank_me92() to authenticated;
notify pgrst,'reload schema';