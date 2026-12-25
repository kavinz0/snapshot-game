-- Ranked play: ratings, results, old seasons and the queue. Only the match server comes here, with a
-- secret key that lives in Vercel; it does the arithmetic (web/match/rating.mjs) and calls the
-- functions below. No names: a player is the SHA-256 of a random code that a browser made up.

create table public.ranked_players (
	owner text primary key check (owner ~ '^[0-9a-f]{64}$'),
	mmr real not null check (mmr between -2000 and 8000),
	games int not null check (games > 0),
	points int check (points >= 0),
	peak int check (peak >= points),
	season smallint not null check (season > 0),
	season_games int not null check (season_games between 0 and games),
	season_peak int check (season_peak >= points),
	recent smallint[] not null check (cardinality(recent) <= 5)
);
create table public.ranked_matches (
	id uuid primary key,
	played_at timestamptz not null default now(),
	season smallint not null check (season > 0),
	mode text not null check (mode ~ '^[a-z_]{1,32}$'),
	map text not null check (map ~ '^[a-z_]{1,32}$'),
	theme text not null check (theme ~ '^[a-z_]{1,32}$'),
	players smallint not null check (players between 1 and 8)
);
create table public.ranked_results (
	match uuid not null references public.ranked_matches on delete cascade,
	seat smallint not null check (seat between 0 and 7),
	owner text not null references public.ranked_players on delete cascade,
	place smallint not null check (place between 1 and 8),
	total smallint not null check (total between 0 and 510),
	photos smallint[] not null check (cardinality(photos) <= 5),
	done smallint not null check (done between 0 and 5),
	placement smallint not null,
	before int,
	change int,
	after int,
	step text not null check (step in ('', 'placed', 'promotion', 'demotion', 'shield')),
	parts jsonb,
	primary key (match, seat),
	unique (match, owner)
);
create index ranked_results_owner on public.ranked_results (owner);
create table public.ranked_seasons (
	owner text not null references public.ranked_players on delete cascade,
	season smallint not null check (season > 0),
	final int,
	peak int,
	games int not null check (games > 0),
	primary key (owner, season)
);
create table public.ranked_queue (
	owner text primary key check (owner ~ '^[0-9a-f]{64}$'),
	mmr real not null,
	points int,
	trip real not null,
	server text not null,
	since timestamptz not null default now(),
	seen timestamptz not null default now(),
	room text check (room ~ '^[A-Z]{8}$')
);

comment on table public.ranked_players is 'Where everybody stands in ranked play. No names.';
comment on column public.ranked_players.mmr is 'The hidden rating. It decides who meets whom and is never sent to a browser.';
comment on column public.ranked_players.points is '0 is Bronze III with 0 RR, 100 for each division. Empty before the fifth match.';
comment on table public.ranked_queue is 'Who is looking for a match right now, on any copy of the server; with a room: who is in one.';

-- One server copy says who is waiting with it and hears who waits anywhere, and which of its own
-- players already have a room.
create function public.ranked_wait(server text, waiting jsonb) returns jsonb language plpgsql set search_path = '' as $$
#variable_conflict use_column
begin
	perform pg_advisory_xact_lock(72656); -- one at a time, so that nobody is placed twice
	delete from public.ranked_queue q where q.seen < now() - case when q.room is null then interval '8 seconds' else interval '10 minutes' end;
	delete from public.ranked_queue q where q.room is null and q.server = ranked_wait.server
		and not exists (select from jsonb_array_elements(ranked_wait.waiting) w where w->>'owner' = q.owner);
	insert into public.ranked_queue as q (owner, mmr, points, trip, server)
		select w->>'owner', (w->>'mmr')::real, (w->>'points')::int, (w->>'trip')::real, ranked_wait.server from jsonb_array_elements(ranked_wait.waiting) w
		on conflict (owner) do update set trip = excluded.trip, server = excluded.server, seen = now() where q.room is null;
	return jsonb_build_object(
		'waiting', (select coalesce(jsonb_agg(jsonb_build_object('owner', q.owner, 'mmr', q.mmr, 'points', q.points, 'trip', q.trip, 'waited', extract(epoch from now() - q.since)) order by q.since, q.owner), '[]') from public.ranked_queue q where q.room is null),
		'rooms', (select coalesce(jsonb_object_agg(q.owner, q.room), '{}') from public.ranked_queue q
			where q.room is not null and exists (select from jsonb_array_elements(ranked_wait.waiting) w where w->>'owner' = q.owner)));
end $$;

-- Gives a room to all of these players, or to none if one of them is gone or taken.
create function public.ranked_claim(owners text[], code text) returns boolean language plpgsql set search_path = '' as $$
begin
	perform pg_advisory_xact_lock(72656);
	if (select count(*) from public.ranked_queue q where q.owner = any(owners) and q.room is null and q.seen >= now() - interval '8 seconds') <> cardinality(owners) then return false; end if;
	update public.ranked_queue q set room = code, seen = now() where q.owner = any(owners);
	return true;
end $$;

create function public.ranked_release(code text) returns void language sql set search_path = '' as $$
	delete from public.ranked_queue q where q.room = code;
$$;

create function public.ranked_rows(owners text[]) returns setof public.ranked_players language sql stable set search_path = '' as $$
	select p.* from public.ranked_players p where p.owner = any(owners);
$$;

-- One finished match with every new rank, all or nothing. Answers "already" when it was saved before.
create function public.ranked_save(match jsonb, results jsonb) returns text language plpgsql set search_path = '' as $$
declare
	r jsonb;
	p jsonb;
	game uuid := (match->>'id')::uuid;
	had int;
begin
	insert into public.ranked_matches (id, season, mode, map, theme, players)
		values (game, (match->>'season')::smallint, match->>'mode', match->>'map', match->>'theme', jsonb_array_length(results)) on conflict do nothing;
	if not found then return 'already'; end if;
	for r in select e from jsonb_array_elements(results) e order by e->>'owner' loop
		p := r->'player';
		select games into had from public.ranked_players where owner = r->>'owner' for update;
		if coalesce(had, 0) <> (p->>'games')::int - 1 and not exists (select from public.ranked_results q where q.match = game and q.owner = r->>'owner') then
			raise exception 'this rank has changed meanwhile';
		end if;
		insert into public.ranked_players (owner, mmr, games, points, peak, season, season_games, season_peak, recent)
			values (r->>'owner', (p->>'mmr')::real, (p->>'games')::int, (p->>'points')::int, (p->>'peak')::int, (p->>'season')::smallint, (p->>'season_games')::int, (p->>'season_peak')::int,
				array(select v::smallint from jsonb_array_elements_text(p->'recent') v))
			on conflict (owner) do update set mmr = excluded.mmr, games = excluded.games, points = excluded.points, peak = excluded.peak, season = excluded.season,
				season_games = excluded.season_games, season_peak = excluded.season_peak, recent = excluded.recent;
		insert into public.ranked_results (match, seat, owner, place, total, photos, done, placement, before, change, after, step, parts)
			values (game, (r->>'seat')::smallint, r->>'owner', (r->>'place')::smallint, (r->>'total')::smallint, array(select v::smallint from jsonb_array_elements_text(r->'photos') v),
				(r->>'done')::smallint, (r->>'placement')::smallint, (r->>'before')::int, (r->>'change')::int, (r->>'after')::int, r->>'step', nullif(r->'parts', 'null'));
		if jsonb_typeof(r->'record') = 'object' then
			insert into public.ranked_seasons (owner, season, final, peak, games)
				values (r->>'owner', (r->'record'->>'season')::smallint, (r->'record'->>'final')::int, (r->'record'->>'peak')::int, (r->'record'->>'games')::int);
		end if;
	end loop;
	return 'ok';
end $$;

create function public.ranked_profile(who text, latest int) returns jsonb language sql stable set search_path = '' as $$
	select jsonb_build_object(
		'player', (select to_jsonb(p) - 'owner' from public.ranked_players p where p.owner = who),
		'matches', (select coalesce(jsonb_agg(m.one order by m.played_at desc), '[]') from (
			select g.played_at, to_jsonb(r) - 'owner' - 'match' - 'seat' || jsonb_build_object('played_at', g.played_at, 'season', g.season, 'mode', g.mode, 'map', g.map, 'theme', g.theme, 'players', g.players) as one
			from public.ranked_results r join public.ranked_matches g on g.id = r.match where r.owner = who order by g.played_at desc limit latest) m),
		'seasons', (select coalesce(jsonb_agg(to_jsonb(s) - 'owner' order by s.season desc), '[]') from public.ranked_seasons s where s.owner = who));
$$;

-- Everything about one player. Answers how many matches there were, or -1 during a match: otherwise
-- whoever is losing could make it impossible to save.
create function public.ranked_forget(who text) returns int language plpgsql set search_path = '' as $$
declare n int;
begin
	perform pg_advisory_xact_lock(72656);
	if exists (select from public.ranked_queue q where q.owner = who and q.room is not null and q.seen >= now() - interval '10 minutes') then return -1; end if;
	select count(*) into n from public.ranked_results r where r.owner = who;
	delete from public.ranked_queue q where q.owner = who;
	delete from public.ranked_players p where p.owner = who; -- results and seasons go with it
	return n;
end $$;

do $$
declare t text; f regprocedure;
begin
	foreach t in array array['ranked_players', 'ranked_matches', 'ranked_results', 'ranked_seasons', 'ranked_queue'] loop
		execute format('alter table public.%I enable row level security', t); -- and no policy: nobody but the server
		execute format('revoke all on public.%I from public, anon, authenticated, service_role', t);
	end loop;
	for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'ranked%' loop
		execute format('revoke all on function %s from public, anon, authenticated', f);
		execute format('grant execute on function %s to service_role', f);
	end loop;
end $$;
grant select, insert, update, delete on public.ranked_players, public.ranked_queue to service_role;
grant select, insert, delete on public.ranked_matches, public.ranked_results, public.ranked_seasons to service_role;
