-- Beat Launcher rankings setup (Supabase SQL editor).
-- Enable anonymous sign-ins in Authentication settings before using.
-- V0.91: separate Ranked-only leaderboard. Previous tables are preserved.
-- Scores and map eligibility are client-reported, not independently verified by the database.
create table if not exists public.launcher_ranked_profiles (
  player_id uuid primary key references auth.users(id) on delete cascade,
  nickname text not null,
  country text not null default '',
  total bigint not null default 0 check(total between 0 and 9007199254740991),
  hardest jsonb,
  popular jsonb,
  updated_at timestamptz not null default now()
);
alter table public.launcher_ranked_profiles enable row level security;
revoke all on public.launcher_ranked_profiles from anon, authenticated;

create or replace function public.save_launcher_ranked_profile(p_nick text,p_country text,p_total bigint,p_hardest jsonb,p_popular jsonb)
returns void language plpgsql security definer set search_path='' as $$
declare cleaned text; h jsonb; p jsonb;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 cleaned := regexp_replace(translate(lower(coalesce(p_nick,'')),'013457','oieast'),'[^a-z]','','g');
 if p_nick is null or p_nick !~ '^[A-Za-z0-9_ -]{3,20}$' or p_nick !~ '[A-Za-z0-9]' or cleaned ~ '(fuck|shit|bitch|cunt|nigger|nigga|faggot|whore|puta|puto|mierda|pendejo|cabron|joder|verga|maricon|imbecil|idiota|retard|nazi)' then raise exception 'Invalid nickname'; end if;
 if p_country is null or p_country !~ '^([A-Z]{2})?$' then raise exception 'Invalid country'; end if;
 if p_total is null or p_total<0 or p_total>9007199254740991 then raise exception 'Invalid total'; end if;
 if p_hardest is not null then
   if p_hardest->>'status' is distinct from 'ranked' or coalesce(p_hardest->>'beatmapId','') !~ '^[1-9][0-9]* jsonb_typeof(p_hardest->'stars') is distinct from 'number' or jsonb_typeof(p_hardest->'notes') is distinct from 'number' or jsonb_typeof(p_hardest->'score') is distinct from 'number' then raise exception 'Invalid hardest'; end if;
   if (p_hardest->>'stars')::numeric < 0 or (p_hardest->>'notes')::numeric not between 1 and 200000 or (p_hardest->>'score')::numeric not between 800000 and 1000000 then raise exception 'Invalid hardest values'; end if;
   h:=jsonb_build_object('title',left(coalesce(p_hardest->>'title',''),140),'artist',left(coalesce(p_hardest->>'artist',''),100),'difficulty',left(coalesce(p_hardest->>'difficulty',''),100),'stars',(p_hardest->>'stars')::numeric,'notes',(p_hardest->>'notes')::integer,'score',(p_hardest->>'score')::integer,'calcVersion',20261129,'status','ranked','beatmapId',(p_hardest->>'beatmapId')::bigint);
 end if;
 if p_popular is not null then
   if jsonb_typeof(p_popular) <> 'object' or jsonb_typeof(p_popular->'count') is distinct from 'number' then raise exception 'Invalid most played'; end if;
   if (p_popular->>'count')::numeric not between 1 and 10000000 then raise exception 'Invalid play count'; end if;
   p:=jsonb_build_object('title',left(coalesce(p_popular->>'title',''),140),'artist',left(coalesce(p_popular->>'artist',''),100),'count',(p_popular->>'count')::integer);
 end if;
 insert into public.launcher_ranked_profiles(player_id,nickname,country,total,hardest,popular) values(auth.uid(),p_nick,p_country,p_total,h,p)
 on conflict(player_id) do update set nickname=excluded.nickname,country=excluded.country,total=excluded.total,hardest=excluded.hardest,popular=excluded.popular,updated_at=now();
end $$;

create or replace function public.remove_launcher_ranked_profile() returns void language sql security definer set search_path='' as $$
 delete from public.launcher_ranked_profiles where player_id=auth.uid();
$$;

create or replace function public.get_launcher_ranked_rankings(p_sort text)
returns table(nickname text,country text,total bigint,hardest jsonb,popular jsonb)
language sql stable security definer set search_path='' as $$
 select p.nickname,p.country,p.total,p.hardest,p.popular
 from public.launcher_ranked_profiles p
 order by
 case when p_sort='hardest' then coalesce((p.hardest->>'stars')::numeric,0) end desc nulls last,
 case when p_sort='hardest' then coalesce((p.hardest->>'notes')::numeric,0) end desc nulls last,
 case when p_sort='hardest' then coalesce((p.hardest->>'score')::numeric,0) end desc nulls last,
 case when p_sort='popular' then coalesce((p.popular->>'count')::numeric,0) end desc nulls last,
 p.total desc,p.nickname,p.player_id
 limit 100;
$$;

revoke all on function public.save_launcher_ranked_profile(text,text,bigint,jsonb,jsonb) from public,anon;
revoke all on function public.remove_launcher_ranked_profile() from public,anon;
revoke all on function public.get_launcher_ranked_rankings(text) from public;
grant execute on function public.save_launcher_ranked_profile(text,text,bigint,jsonb,jsonb) to authenticated;
grant execute on function public.remove_launcher_ranked_profile() to authenticated;
grant execute on function public.get_launcher_ranked_rankings(text) to anon,authenticated;

-- V0.69: old clears below 80% no longer qualify. Total score and play counts are preserved.
update public.launcher_ranked_profiles set hardest=null where hardest is not null and (hardest->>'score')::numeric < 800000;
 or jsonb_typeof(p_hardest) <> 'object' or jsonb_typeof(p_hardest->'stars') is distinct from 'number' or jsonb_typeof(p_hardest->'notes') is distinct from 'number' or jsonb_typeof(p_hardest->'score') is distinct from 'number' then raise exception 'Invalid hardest'; end if;
   if (p_hardest->>'stars')::numeric not between 0 and 1000 or (p_hardest->>'notes')::numeric not between 1 and 200000 or (p_hardest->>'score')::numeric not between 800000 and 1000000 then raise exception 'Invalid hardest values'; end if;
   h:=jsonb_build_object('title',left(coalesce(p_hardest->>'title',''),140),'artist',left(coalesce(p_hardest->>'artist',''),100),'difficulty',left(coalesce(p_hardest->>'difficulty',''),100),'stars',(p_hardest->>'stars')::numeric,'notes',(p_hardest->>'notes')::integer,'score',(p_hardest->>'score')::integer,'calcVersion',20241007);
 end if;
 if p_popular is not null then
   if jsonb_typeof(p_popular) <> 'object' or jsonb_typeof(p_popular->'count') is distinct from 'number' then raise exception 'Invalid most played'; end if;
   if (p_popular->>'count')::numeric not between 1 and 10000000 then raise exception 'Invalid play count'; end if;
   p:=jsonb_build_object('title',left(coalesce(p_popular->>'title',''),140),'artist',left(coalesce(p_popular->>'artist',''),100),'count',(p_popular->>'count')::integer);
 end if;
 insert into public.launcher_ranked_profiles(player_id,nickname,country,total,hardest,popular) values(auth.uid(),p_nick,p_country,p_total,h,p)
 on conflict(player_id) do update set nickname=excluded.nickname,country=excluded.country,total=excluded.total,hardest=excluded.hardest,popular=excluded.popular,updated_at=now();
end $$;

create or replace function public.remove_launcher_ranked_profile() returns void language sql security definer set search_path='' as $$
 delete from public.launcher_ranked_profiles where player_id=auth.uid();
$$;

create or replace function public.get_launcher_ranked_rankings(p_sort text)
returns table(nickname text,country text,total bigint,hardest jsonb,popular jsonb)
language sql stable security definer set search_path='' as $$
 select p.nickname,p.country,p.total,p.hardest,p.popular
 from public.launcher_ranked_profiles p
 order by
 case when p_sort='hardest' then coalesce((p.hardest->>'stars')::numeric,0) end desc nulls last,
 case when p_sort='hardest' then coalesce((p.hardest->>'notes')::numeric,0) end desc nulls last,
 case when p_sort='hardest' then coalesce((p.hardest->>'score')::numeric,0) end desc nulls last,
 case when p_sort='popular' then coalesce((p.popular->>'count')::numeric,0) end desc nulls last,
 p.total desc,p.nickname,p.player_id
 limit 100;
$$;

revoke all on function public.save_launcher_ranked_profile(text,text,bigint,jsonb,jsonb) from public,anon;
revoke all on function public.remove_launcher_ranked_profile() from public,anon;
revoke all on function public.get_launcher_ranked_rankings(text) from public;
grant execute on function public.save_launcher_ranked_profile(text,text,bigint,jsonb,jsonb) to authenticated;
grant execute on function public.remove_launcher_ranked_profile() to authenticated;
grant execute on function public.get_launcher_ranked_rankings(text) to anon,authenticated;

-- V0.69: old clears below 80% no longer qualify. Total score and play counts are preserved.
update public.launcher_ranked_profiles set hardest=null where hardest is not null and (hardest->>'score')::numeric < 800000;
