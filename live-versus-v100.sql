create table if not exists bl_private92.live_duels100(
 code text primary key default upper(substr(replace(gen_random_uuid()::text,'-',''),1,12)),
 host uuid not null references auth.users(id) on delete cascade, guest uuid references auth.users(id) on delete cascade,
 beatmap bigint not null check(beatmap>0), fingerprint text not null check(fingerprint ~ '^[a-f0-9]{64}$'),
 title text not null, difficulty text not null, note_count int not null check(note_count between 1 and 200000),
 duration int not null check(duration between 1 and 14400),
 host_ready timestamptz, guest_ready timestamptz,start_at timestamptz,
 host_live jsonb, guest_live jsonb,host_final jsonb,guest_final jsonb,
 host_forfeit boolean not null default false,guest_forfeit boolean not null default false,
 expires_at timestamptz not null default now()+interval '5 hours',check(guest is null or guest<>host)
);
alter table bl_private92.live_duels100 enable row level security;
revoke all on bl_private92.live_duels100 from public,anon,authenticated;
create index if not exists live_duels100_host on bl_private92.live_duels100(host);
create or replace function bl_private92.live_json100(r bl_private92.live_duels100,u uuid) returns jsonb language sql stable security invoker set search_path='' as $$
 select jsonb_build_object('code',r.code,'role',case when r.host=u then 'host' else 'guest' end,'joined',r.guest is not null,'beatmap',r.beatmap,'fingerprint',r.fingerprint,'title',r.title,'difficulty',r.difficulty,'note_count',r.note_count,'duration',r.duration,'host_ready',r.host_ready is not null and (r.start_at is not null or r.host_ready>now()-interval '12 seconds'),'guest_ready',r.guest_ready is not null and (r.start_at is not null or r.guest_ready>now()-interval '12 seconds'),'start_at',r.start_at,'server_now',clock_timestamp(),'host_live',r.host_live,'guest_live',r.guest_live,'host_final',r.host_final,'guest_final',r.guest_final,'host_forfeit',r.host_forfeit,'guest_forfeit',r.guest_forfeit,'host_name',coalesce((select nickname from bl_private92.profiles where player_id=r.host and visible),'Player 1'),'guest_name',coalesce((select nickname from bl_private92.profiles where player_id=r.guest and visible),'Player 2'));
$$;
revoke all on function bl_private92.live_json100(bl_private92.live_duels100,uuid) from public,anon,authenticated;
create or replace function public.bl_live_duel100(p_action text,p_code text default null,p_beatmap bigint default null,p_hash text default null,p_title text default null,p_diff text default null,p_notes int default null,p_duration int default null,p_stats jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();r bl_private92.live_duels100;h boolean; m int;pf int;g int;b int;mi int;cnt int;mx int;cb int;v jsonb;
begin
 if u is null then raise exception 'Authentication required';end if;
 if p_action='create' then
  perform pg_advisory_xact_lock(hashtextextended(u::text,100));
  delete from bl_private92.live_duels100 where host=u and expires_at<=now();
  if (select count(*) from bl_private92.live_duels100 where host=u)>=15 then raise exception 'Too many rooms';end if;
  insert into bl_private92.live_duels100(host,beatmap,fingerprint,title,difficulty,note_count,duration) values(u,p_beatmap,p_hash,left(p_title,160),left(p_diff,120),p_notes,p_duration) returning * into r;
  return bl_private92.live_json100(r,u);
 end if;
 select * into r from bl_private92.live_duels100 where code=upper(p_code) and expires_at>now() for update;
 if not found then raise exception 'Room unavailable';end if;
 if p_action='join' and r.host<>u and r.guest is distinct from u then
  if r.guest is not null or r.start_at is not null or r.host_forfeit then raise exception 'Room unavailable';end if;
  update bl_private92.live_duels100 set guest=u where code=r.code returning * into r;
 end if;
 if r.host<>u and r.guest is distinct from u then raise exception 'Room unavailable';end if;
 h:=r.host=u;
 if p_action='ready' then
  if r.start_at is not null or r.host_forfeit or r.guest_forfeit then raise exception 'Match already scheduled or ended';end if;
  if p_hash is distinct from r.fingerprint or p_notes is distinct from r.note_count then raise exception 'Beatmap does not match';end if;
  update bl_private92.live_duels100 set host_ready=case when h then now() else host_ready end,guest_ready=case when not h then now() else guest_ready end where code=r.code returning * into r;
 elsif p_action='poll' then
  if r.start_at is null and p_hash=r.fingerprint then
   update bl_private92.live_duels100 set host_ready=case when h and host_ready is not null then now() else host_ready end,guest_ready=case when not h and guest_ready is not null then now() else guest_ready end where code=r.code returning * into r;
  end if;
 elsif p_action='unready' then
  if r.start_at is not null then raise exception 'Match already scheduled';end if;
  update bl_private92.live_duels100 set host_ready=case when h then null else host_ready end,guest_ready=case when not h then null else guest_ready end where code=r.code returning * into r;
 elsif p_action='leave' then
  if r.start_at is null and not h then update bl_private92.live_duels100 set guest=null,guest_ready=null,host_ready=null where code=r.code returning * into r;
  elsif r.start_at is null or (h and r.host_final is null) or (not h and r.guest_final is null) then
   update bl_private92.live_duels100 set host_forfeit=host_forfeit or h,guest_forfeit=guest_forfeit or not h where code=r.code returning * into r;
  end if;
 elsif p_action in ('live','final') then
  if r.start_at is null or clock_timestamp()<r.start_at-interval '1 second' or r.host_forfeit or r.guest_forfeit then return bl_private92.live_json100(r,u);end if;
  if (h and r.host_final is not null) or (not h and r.guest_final is not null) then return bl_private92.live_json100(r,u);end if;
  m:=(p_stats->>'marvelous')::int;pf:=(p_stats->>'perfect')::int;g:=(p_stats->>'good')::int;b:=(p_stats->>'bad')::int;mi:=(p_stats->>'miss')::int;mx:=(p_stats->>'max_combo')::int;cb:=(p_stats->>'combo')::int;
  if m is null or pf is null or g is null or b is null or mi is null or mx is null or cb is null or least(m,pf,g,b,mi,mx,cb)<0 or greatest(m,pf,g,b,mi,mx,cb)>r.note_count then raise exception 'Invalid stats';end if;
  cnt:=m+pf+g+b+mi;
  if cnt>r.note_count or mx>cnt-mi or cb>mx then raise exception 'Invalid stats';end if;
  if p_action='final' and (cnt<>r.note_count or clock_timestamp()<r.start_at+make_interval(secs=>greatest(0,r.duration-4))) then raise exception 'Match not complete';end if;
  v:=jsonb_build_object('score',round((300.0*(m+pf)+200*g+100*b)/(300*r.note_count)*1000000),'accuracy',case when cnt=0 then 0 else round((300.0*(m+pf)+200*g+100*b)/(300*cnt)*100,2) end,'marvelous',m,'perfect',pf,'good',g,'bad',b,'miss',mi,'combo',cb,'max_combo',mx,'judged',cnt,'updated_at',clock_timestamp());
  if h then update bl_private92.live_duels100 set host_live=v,host_final=case when p_action='final' then v else host_final end where code=r.code returning * into r;
  else update bl_private92.live_duels100 set guest_live=v,guest_final=case when p_action='final' then v else guest_final end where code=r.code returning * into r;end if;
 elsif p_action<>'join' then raise exception 'Invalid action';end if;
 if r.start_at is null and r.guest is not null and not r.host_forfeit and not r.guest_forfeit and r.host_ready>now()-interval '12 seconds' and r.guest_ready>now()-interval '12 seconds' then
  update bl_private92.live_duels100 set start_at=clock_timestamp()+interval '8 seconds' where code=r.code returning * into r;
 end if;
 return bl_private92.live_json100(r,u);
end $$;
revoke all on function public.bl_live_duel100(text,text,bigint,text,text,text,int,int,jsonb) from public,anon;
grant execute on function public.bl_live_duel100(text,text,bigint,text,text,text,int,int,jsonb) to authenticated;
notify pgrst,'reload schema';