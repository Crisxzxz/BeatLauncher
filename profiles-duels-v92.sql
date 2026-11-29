-- Beat Launcher v0.92: private run history and two-player score challenges.
create table if not exists public.launcher_runs92 (
 player_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 run_id uuid not null,
 played_at timestamptz not null default now(),
 title text not null check(char_length(title)<=160),
 difficulty text not null check(char_length(difficulty)<=120),
 score integer not null check(score between 0 and 1000000),
 accuracy numeric not null check(accuracy between 0 and 100),
 seconds integer not null check(seconds between 1 and 14400),
 combo integer not null check(combo between 0 and 200000),
 primary key(player_id,run_id)
);
alter table public.launcher_runs92 enable row level security;
revoke all on public.launcher_runs92 from public,anon,authenticated;
grant select,insert on public.launcher_runs92 to authenticated;
create policy runs92_read on public.launcher_runs92 for select to authenticated using ((select auth.uid())=player_id);
create policy runs92_insert on public.launcher_runs92 for insert to authenticated with check ((select auth.uid())=player_id);
create index if not exists launcher_runs92_recent on public.launcher_runs92(player_id,played_at desc);
create or replace function public.bl_profile_stats92() returns jsonb language sql stable security invoker set search_path='' as $$
 select jsonb_build_object('plays',count(*),'seconds',coalesce(sum(seconds),0),'accuracy',coalesce(avg(accuracy),0),'best',coalesce(max(score),0),'combo',coalesce(max(combo),0),'clears',count(*) filter(where accuracy>=80),'xp',coalesce(sum(10+floor(score/10000.0)+least(60,floor(seconds/10.0))),0),'history',coalesce((select jsonb_agg(to_jsonb(h) order by h.played_at desc) from (select title,difficulty,accuracy,score,played_at from public.launcher_runs92 where player_id=(select auth.uid()) order by played_at desc limit 30) h),'[]'::jsonb)) from public.launcher_runs92 where player_id=(select auth.uid());
$$;
revoke all on function public.bl_profile_stats92() from public,anon;
grant execute on function public.bl_profile_stats92() to authenticated;

create schema if not exists bl_private92;
revoke all on schema bl_private92 from public,anon,authenticated;
create table if not exists bl_private92.duels(
 code text primary key default upper(substr(replace(gen_random_uuid()::text,'-',''),1,12)),
 host uuid not null references auth.users(id) on delete cascade,
 guest uuid references auth.users(id) on delete cascade,
 beatmap bigint not null check(beatmap>0),
 chart text not null check(char_length(chart) between 1 and 100),
 title text not null check(char_length(title)<=160),
 difficulty text not null check(char_length(difficulty)<=120),
 host_score integer check(host_score between 0 and 1000000),
 guest_score integer check(guest_score between 0 and 1000000),
 created_at timestamptz not null default now(),
 expires_at timestamptz not null default now()+interval '2 hours',
 check(guest is null or guest<>host)
);
alter table bl_private92.duels enable row level security;
revoke all on bl_private92.duels from public,anon,authenticated;
create index if not exists duels_host92 on bl_private92.duels(host);
create or replace function bl_private92.duel_json(r bl_private92.duels, who uuid) returns jsonb language sql stable security invoker set search_path='' as $$
 select jsonb_build_object('code',r.code,'role',case when r.host=who then 'host' else 'guest' end,'joined',r.guest is not null,'beatmap',r.beatmap,'chart',r.chart,'title',r.title,'difficulty',r.difficulty,'host_score',r.host_score,'guest_score',r.guest_score,'expires_at',r.expires_at);
$$;
revoke all on function bl_private92.duel_json(bl_private92.duels,uuid) from public,anon,authenticated;
create or replace function public.bl_duel_create92(p_beatmap bigint,p_chart text,p_title text,p_difficulty text) returns jsonb language plpgsql security definer set search_path='' as $$
 declare u uuid:=auth.uid(); r bl_private92.duels;
 begin
 if u is null then raise exception 'Authentication required'; end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,92));
 delete from bl_private92.duels where host=u and expires_at<=now();
 if (select count(*) from bl_private92.duels where host=u)>=10 then raise exception 'Too many active rooms'; end if;
 insert into bl_private92.duels(host,beatmap,chart,title,difficulty) values(u,p_beatmap,p_chart,left(p_title,160),left(p_difficulty,120)) returning * into r;
 return bl_private92.duel_json(r,u);
 end $$;
create or replace function public.bl_duel_join92(p_code text) returns jsonb language plpgsql security definer set search_path='' as $$
 declare u uuid:=auth.uid(); r bl_private92.duels;
 begin
 if u is null then raise exception 'Authentication required'; end if;
 select * into r from bl_private92.duels where code=upper(p_code) and expires_at>now() for update;
 if not found then raise exception 'Room unavailable'; end if;
 if r.host<>u and r.guest is distinct from u then
 if r.guest is not null then raise exception 'Room full'; end if;
 update bl_private92.duels set guest=u where code=r.code returning * into r;
 end if;
 return bl_private92.duel_json(r,u);
 end $$;
create or replace function public.bl_duel_state92(p_code text) returns jsonb language plpgsql stable security definer set search_path='' as $$
 declare u uuid:=auth.uid(); r bl_private92.duels;
 begin
 if u is null then raise exception 'Authentication required'; end if;
 select * into r from bl_private92.duels where code=upper(p_code) and expires_at>now() and (host=u or guest=u);
 if not found then raise exception 'Room unavailable'; end if;
 return bl_private92.duel_json(r,u);
 end $$;
create or replace function public.bl_duel_submit92(p_code text,p_beatmap bigint,p_chart text,p_score integer) returns jsonb language plpgsql security definer set search_path='' as $$
 declare u uuid:=auth.uid(); r bl_private92.duels;
 begin
 if u is null then raise exception 'Authentication required'; end if;
 select * into r from bl_private92.duels where code=upper(p_code) and expires_at>now() and (host=u or guest=u) for update;
 if not found or r.guest is null then raise exception 'Room unavailable or waiting for opponent'; end if;
 if r.beatmap<>p_beatmap or r.chart<>p_chart or p_score is null or p_score not between 0 and 1000000 then raise exception 'Invalid match result'; end if;
 if r.host=u and r.host_score is null then update bl_private92.duels set host_score=p_score where code=r.code returning * into r;
 elsif r.guest=u and r.guest_score is null then update bl_private92.duels set guest_score=p_score where code=r.code returning * into r;
 else raise exception 'Result already submitted'; end if;
 return bl_private92.duel_json(r,u);
 end $$;
revoke all on function public.bl_duel_create92(bigint,text,text,text),public.bl_duel_join92(text),public.bl_duel_state92(text),public.bl_duel_submit92(text,bigint,text,integer) from public,anon;
grant execute on function public.bl_duel_create92(bigint,text,text,text),public.bl_duel_join92(text),public.bl_duel_state92(text),public.bl_duel_submit92(text,bigint,text,integer) to authenticated;
notify pgrst,'reload schema';