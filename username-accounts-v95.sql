-- Username registration throttling; accessible only to trusted server code.
create table if not exists bl_private92.username_attempts95 (
  player_id uuid primary key references auth.users(id) on delete cascade,
  window_start timestamptz not null default now(),
  attempts integer not null default 0 check(attempts>=0),
  last_attempt timestamptz not null default 'epoch'
);
alter table bl_private92.username_attempts95 enable row level security;
revoke all on bl_private92.username_attempts95 from public,anon,authenticated;
create or replace function public.bl_username_slot95(p_player uuid)
returns boolean language plpgsql security definer set search_path='' as $$
declare r bl_private92.username_attempts95;
begin
 if p_player is null then return false; end if;
 insert into bl_private92.username_attempts95(player_id) values(p_player) on conflict do nothing;
 select * into r from bl_private92.username_attempts95 where player_id=p_player for update;
 if r.last_attempt > now()-interval '10 seconds' then return false; end if;
 if r.window_start>now()-interval '1 hour' and r.attempts>=5 then return false; end if;
 update bl_private92.username_attempts95 set attempts=case when r.window_start<=now()-interval '1 hour' then 1 else r.attempts+1 end,window_start=case when r.window_start<=now()-interval '1 hour' then now() else r.window_start end,last_attempt=now() where player_id=p_player;
 return true;
end $$;
revoke all on function public.bl_username_slot95(uuid) from public,anon,authenticated;
grant execute on function public.bl_username_slot95(uuid) to service_role;
notify pgrst,'reload schema';