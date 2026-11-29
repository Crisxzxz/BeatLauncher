alter table bl_private92.profiles add column if not exists country text not null default '' check(country ~ '^([A-Z]{2})?$');
alter table bl_private92.profiles add column if not exists theme text not null default 'aurora' check(theme in ('aurora','sakura','ocean','midnight','sunset','mono'));
create or replace function public.bl_profile_appearance96(p_nick text,p_visible boolean,p_country text,p_theme text) returns void language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 if p_country is null or p_country !~ '^([A-Z]{2})?$' or p_theme is null or p_theme not in ('aurora','sakura','ocean','midnight','sunset','mono') then raise exception 'Invalid appearance'; end if;
 perform public.bl_profile_save92(p_nick,p_visible);
 update bl_private92.profiles set country=p_country,theme=p_theme where player_id=auth.uid();
 update public.launcher_ranked_profiles set nickname=p_nick,country=p_country where player_id=auth.uid();
end $$;
create or replace function public.bl_profile_me92() returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('nickname',p.nickname,'visible',p.visible,'country',p.country,'theme',p.theme,'rank',(select jsonb_build_object('nickname',r.nickname,'country',r.country,'total',r.total,'hardest',r.hardest) from public.launcher_ranked_profiles r where r.player_id=auth.uid())) from bl_private92.profiles p where p.player_id=auth.uid();
$$;
create or replace function public.bl_profile_directory92(p_query text) returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(q)),'[]'::jsonb) from (
 select p.nickname,p.country,p.theme,count(r.run_id) plays,coalesce(sum(r.seconds),0) seconds,coalesce(round(avg(r.accuracy),2),0) accuracy,coalesce(max(r.score),0) best,coalesce(max(r.combo),0) combo,count(r.run_id) filter(where r.accuracy>=80) clears,coalesce(sum(10+floor(r.score/10000.0)+least(60,floor(r.seconds/10.0))),0) xp
 from bl_private92.profiles p left join public.launcher_runs92 r on r.player_id=p.player_id
 where auth.uid() is not null and p.visible and (coalesce(p_query,'')='' or strpos(lower(p.nickname),lower(left(p_query,20)))>0)
 group by p.player_id,p.nickname,p.country,p.theme order by xp desc,p.nickname limit 30
 ) q;
$$;
revoke all on function public.bl_profile_appearance96(text,boolean,text,text),public.bl_profile_me92(),public.bl_profile_directory92(text) from public,anon;
grant execute on function public.bl_profile_appearance96(text,boolean,text,text),public.bl_profile_me92(),public.bl_profile_directory92(text) to authenticated;
notify pgrst,'reload schema';