alter table bl_private92.profiles add column if not exists public_id uuid not null default gen_random_uuid();
create unique index if not exists bl_profiles_public_id102 on bl_private92.profiles(public_id);
create or replace function public.bl_profile_directory92(p_query text) returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(q)),'[]'::jsonb) from (
 select p.public_id,p.nickname,p.country,count(r.run_id) plays,coalesce(sum(r.seconds),0) seconds,coalesce(round(avg(r.accuracy),2),0) accuracy,coalesce(max(r.score),0) best,coalesce(max(r.combo),0) combo,count(r.run_id) filter(where r.accuracy>=80) clears,coalesce(sum(10+floor(r.score/10000.0)+least(60,floor(r.seconds/10.0))),0) xp
 from bl_private92.profiles p left join public.launcher_runs92 r on r.player_id=p.player_id
 where auth.uid() is not null and p.visible and (coalesce(p_query,'')='' or strpos(lower(p.nickname),lower(left(p_query,20)))>0)
 group by p.player_id,p.public_id,p.nickname,p.country order by xp desc,p.nickname limit 30
 ) q;
$$;
create or replace function public.bl_public_profile102(p_public_id uuid) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('nickname',p.nickname,'country',p.country,'plays',count(r.run_id),'seconds',coalesce(sum(r.seconds),0),'accuracy',coalesce(avg(r.accuracy),0),'best',coalesce(max(r.score),0),'combo',coalesce(max(r.combo),0),'clears',count(r.run_id) filter(where r.accuracy>=80),'xp',coalesce(sum(10+floor(r.score/10000.0)+least(60,floor(r.seconds/10.0))),0),
 'history',coalesce((select jsonb_agg(to_jsonb(h) order by h.seq desc) from (select title,difficulty,accuracy,score,combo,seconds,row_number() over(order by played_at,run_id) seq from public.launcher_runs92 where player_id=p.player_id order by played_at desc,run_id desc limit 30) h),'[]'::jsonb),
 'top',coalesce((select jsonb_agg(to_jsonb(t) order by t.score desc,t.accuracy desc) from (select * from (select distinct on (title,difficulty) title,difficulty,score,accuracy,combo from public.launcher_runs92 where player_id=p.player_id order by title,difficulty,score desc,accuracy desc) bests order by score desc,accuracy desc limit 10) t),'[]'::jsonb))
 from bl_private92.profiles p left join public.launcher_runs92 r on r.player_id=p.player_id
 where auth.uid() is not null and p.visible and p.public_id=p_public_id
 group by p.player_id,p.nickname,p.country;
$$;
revoke all on function public.bl_public_profile102(uuid) from public,anon;
grant execute on function public.bl_public_profile102(uuid) to authenticated;
notify pgrst,'reload schema';