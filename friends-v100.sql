create table if not exists bl_private92.friend_codes100(user_id uuid primary key references auth.users(id) on delete cascade,code text unique not null default upper(substr(replace(gen_random_uuid()::text,'-',''),1,16)));
create table if not exists bl_private92.friendships100(a uuid not null references auth.users(id) on delete cascade,b uuid not null references auth.users(id) on delete cascade,requester uuid not null,accepted boolean not null default false,created_at timestamptz not null default now(),primary key(a,b),check(a<b),check(requester in(a,b)));
create table if not exists bl_private92.friend_invites100(room_code text primary key references bl_private92.live_duels100(code) on delete cascade,sender uuid not null references auth.users(id) on delete cascade,recipient uuid not null references auth.users(id) on delete cascade,created_at timestamptz not null default now(),check(sender<>recipient));
alter table bl_private92.friend_codes100 enable row level security;alter table bl_private92.friendships100 enable row level security;alter table bl_private92.friend_invites100 enable row level security;
revoke all on bl_private92.friend_codes100,bl_private92.friendships100,bl_private92.friend_invites100 from public,anon,authenticated;
create or replace function public.bl_friends100(p_action text default 'list',p_friend_code text default null,p_peer uuid default null,p_room text default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();v uuid; c text; r bl_private92.live_duels100;
begin
 if u is null then raise exception 'Authentication required';end if;
 if coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then raise exception 'Create an account to add friends';end if;
 insert into bl_private92.friend_codes100(user_id) values(u) on conflict do nothing;
 if p_action='add' then
  select user_id into v from bl_private92.friend_codes100 where code=upper(p_friend_code);
  if v is null or v=u then raise exception 'Invalid friend code';end if;
  if (select count(*) from bl_private92.friendships100 where a=u or b=u)>=100 then raise exception 'Friend limit reached';end if;
  if (select count(*) from bl_private92.friendships100 where requester=u and not accepted and created_at>now()-interval '1 day')>=10 then raise exception 'Too many pending requests';end if;
  insert into bl_private92.friendships100(a,b,requester) values(least(u,v),greatest(u,v),u) on conflict do nothing;
 elsif p_action='accept' then
  update bl_private92.friendships100 set accepted=true where a=least(u,p_peer) and b=greatest(u,p_peer) and requester=p_peer;
 elsif p_action='remove' then
  delete from bl_private92.friend_invites100 where (sender=u and recipient=p_peer) or (sender=p_peer and recipient=u);
  delete from bl_private92.friendships100 where a=least(u,p_peer) and b=greatest(u,p_peer);
 elsif p_action='invite' then
  if not exists(select 1 from bl_private92.friendships100 where a=least(u,p_peer) and b=greatest(u,p_peer) and accepted) then raise exception 'Not friends';end if;
  select * into r from bl_private92.live_duels100 where code=upper(p_room) and host=u and guest is null and start_at is null and not host_forfeit and expires_at>now();
  if not found then raise exception 'Room unavailable';end if;
  if (select count(*) from bl_private92.friend_invites100 where sender=u and created_at>now()-interval '1 hour')>=10 then raise exception 'Too many invitations';end if;
  insert into bl_private92.friend_invites100(room_code,sender,recipient) values(r.code,u,p_peer) on conflict do nothing;
 elsif p_action='dismiss' then
  delete from bl_private92.friend_invites100 where room_code=upper(p_room) and recipient=u;
 elsif p_action='rotate' then
  update bl_private92.friend_codes100 set code=upper(substr(replace(gen_random_uuid()::text,'-',''),1,16)) where user_id=u;
 elsif p_action<>'list' then raise exception 'Invalid action';end if;
 select code into c from bl_private92.friend_codes100 where user_id=u;
 return jsonb_build_object('code',c,'friends',coalesce((select jsonb_agg(to_jsonb(f)) from (select x.peer id,coalesce(p.nickname,'Player') nickname,x.accepted,x.requester=u outgoing from (select case when a=u then b else a end peer,accepted,requester from bl_private92.friendships100 where a=u or b=u) x left join bl_private92.profiles p on p.player_id=x.peer order by x.accepted desc,p.nickname limit 100) f),'[]'::jsonb),'invites',coalesce((select jsonb_agg(to_jsonb(i)) from (select d.code,d.title,d.difficulty,coalesce(p.nickname,'Friend') nickname from bl_private92.friend_invites100 n join bl_private92.live_duels100 d on d.code=n.room_code left join bl_private92.profiles p on p.player_id=n.sender where n.recipient=u and d.guest is null and not d.host_forfeit and d.expires_at>now() order by n.created_at desc limit 20) i),'[]'::jsonb));
end $$;
revoke all on function public.bl_friends100(text,text,uuid,text) from public,anon;
grant execute on function public.bl_friends100(text,text,uuid,text) to authenticated;
notify pgrst,'reload schema';