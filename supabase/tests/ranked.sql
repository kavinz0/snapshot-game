-- What the tables and functions for ranked play must do and refuse. Undoes everything it writes, so it
-- may run on the real database. An error means that a check failed; the last line answers
-- "ranked: all passed".
begin;

create function pg_temp.refused(what text, wanted text, statement text) returns void language plpgsql as $$
begin
	begin
		execute statement;
	exception when others then
		if sqlstate = wanted then return; end if;
		raise exception 'FAILED %: refused with % (%), not %', what, sqlstate, sqlerrm, wanted;
	end;
	raise exception 'FAILED %: it was allowed', what;
end $$;
create function pg_temp.must(what text, yes boolean) returns void language plpgsql as $$
begin if yes is not true then raise exception 'FAILED %', what; end if; end $$;
create function pg_temp.who(n int) returns text language sql as $$ select repeat(to_hex(n), 64) $$;
create function pg_temp.waits(variadic n int[]) returns jsonb language sql as $$
	select coalesce(jsonb_agg(jsonb_build_object('owner', pg_temp.who(i), 'mmr', 1500 + i, 'points', null, 'trip', 0.05)), '[]') from unnest(n) i $$;
create function pg_temp.game(n int) returns jsonb language sql as $$
	select jsonb_build_object('id', '00000000-0000-4000-8000-' || lpad(n::text, 12, '0'), 'season', 1, 'mode', 'gold', 'map', 'evergreen', 'theme', 'golden_hour') $$;
create function pg_temp.row(n int, games int, points int, record jsonb default null) returns jsonb language sql as $$
	select jsonb_build_object('seat', n, 'owner', pg_temp.who(n), 'place', n, 'total', 300, 'photos', '[80, 70, 90, 60, 0]'::jsonb, 'done', 4,
		'placement', 0, 'before', points - 20, 'change', 20, 'after', points, 'step', '', 'parts', '{"result": 20}'::jsonb, 'record', record,
		'player', jsonb_build_object('mmr', 1512.5, 'games', games, 'points', points, 'peak', points, 'season', 1, 'season_games', games, 'season_peak', points, 'recent', '[300, 280]'::jsonb)) $$;
grant execute on all functions in schema pg_temp to public;

set local role service_role;
do $$
declare
	r jsonb;
	n int;
begin
	-- the queue
	r := public.ranked_wait('one', pg_temp.waits(1, 2));
	perform pg_temp.must('both are waiting', jsonb_array_length(r->'waiting') = 2 and r->'rooms' = '{}');
	r := public.ranked_wait('two', pg_temp.waits(3));
	perform pg_temp.must('another server sees them all', jsonb_array_length(r->'waiting') = 3);
	perform pg_temp.must('with what matching needs', (r->'waiting'->0) ?& array['owner', 'mmr', 'points', 'trip', 'waited']);
	update public.ranked_queue set since = now() - interval '40 seconds' where owner = pg_temp.who(1);
	r := public.ranked_wait('two', pg_temp.waits(1, 3));
	perform pg_temp.must('whoever comes back through another server keeps the time', (r->'waiting'->0->>'owner') = pg_temp.who(1) and (r->'waiting'->0->>'waited')::real >= 40);
	r := public.ranked_wait('one', pg_temp.waits(2));
	perform pg_temp.must('and is not taken out by the first one', jsonb_array_length(r->'waiting') = 3);
	perform pg_temp.must('three are taken together', public.ranked_claim(array[pg_temp.who(1), pg_temp.who(2), pg_temp.who(3)], 'RABCDEFG'));
	perform pg_temp.must('nobody is taken twice', not public.ranked_claim(array[pg_temp.who(3), pg_temp.who(1)], 'RHJKMNPQ'));
	perform pg_temp.must('or when somebody is not there', not public.ranked_claim(array[pg_temp.who(3), pg_temp.who(9)], 'RHJKMNPQ'));
	r := public.ranked_wait('one', pg_temp.waits(2));
	perform pg_temp.must('they are told where', r->'rooms' = jsonb_build_object(pg_temp.who(2), 'RABCDEFG') and jsonb_array_length(r->'waiting') = 0);
	perform public.ranked_wait('two', '[]');
	perform pg_temp.must('a match keeps its players', (select count(*) = 3 from public.ranked_queue where room = 'RABCDEFG'));
	perform pg_temp.must('who cannot delete everything meanwhile', public.ranked_forget(pg_temp.who(1)) = -1);
	perform public.ranked_release('RABCDEFG');
	perform pg_temp.must('until it is over', not exists (select from public.ranked_queue where room = 'RABCDEFG'));
	perform public.ranked_wait('one', pg_temp.waits(4, 5));
	update public.ranked_queue set seen = now() - interval '20 seconds' where owner = pg_temp.who(4);
	perform pg_temp.must('a server that died leaves nobody behind', not public.ranked_claim(array[pg_temp.who(4), pg_temp.who(5)], 'RHJKMNPQ'));
	r := public.ranked_wait('two', '[]');
	perform pg_temp.must('and is cleaned up', not exists (select from public.ranked_queue where owner = pg_temp.who(4)));
	perform public.ranked_wait('one', '[]');
	perform pg_temp.must('whoever stops looking is gone at once', not exists (select from public.ranked_queue where owner = pg_temp.who(5)));
	perform pg_temp.refused('a player code that is not a fingerprint', '23514', $q$select public.ranked_wait('one', '[{"owner": "Ana", "mmr": 1500, "trip": 0}]')$q$);

	-- results
	perform pg_temp.must('a match is saved', public.ranked_save(pg_temp.game(1), jsonb_build_array(pg_temp.row(1, 1, 620), pg_temp.row(2, 1, 580), pg_temp.row(3, 1, 500))) = 'ok');
	perform pg_temp.must('the same match never counts twice', public.ranked_save(pg_temp.game(1), jsonb_build_array(pg_temp.row(1, 2, 640))) = 'already');
	perform pg_temp.must('and changed nothing', (select games = 1 and points = 620 from public.ranked_players where owner = pg_temp.who(1)));
	perform pg_temp.refused('a rank that was worked out from old numbers', 'P0001', format('select public.ranked_save(%L, %L)', pg_temp.game(2), jsonb_build_array(pg_temp.row(2, 2, 600), pg_temp.row(1, 5, 700))));
	perform pg_temp.must('all or nothing', (select games = 1 from public.ranked_players where owner = pg_temp.who(2)) and not exists (select from public.ranked_matches where id = (pg_temp.game(2)->>'id')::uuid));
	perform pg_temp.refused('the same player twice', '23505', format('select public.ranked_save(%L, %L)', pg_temp.game(3), jsonb_build_array(pg_temp.row(4, 1, 600), pg_temp.row(4, 1, 600) || '{"seat": 5}')));
	perform pg_temp.refused('more points than there are', '23514', format('select public.ranked_save(%L, %L)', pg_temp.game(3), jsonb_build_array(pg_temp.row(4, 1, 600) || '{"total": 900}')));
	perform public.ranked_save(pg_temp.game(4), jsonb_build_array(pg_temp.row(1, 2, 640, '{"season": 1, "final": 620, "peak": 700, "games": 1}')));

	-- the profile
	r := public.ranked_profile(pg_temp.who(1), 10);
	perform pg_temp.must('the profile has the player', (r->'player'->>'points')::int = 640 and (r->'player'->>'games')::int = 2);
	perform pg_temp.must('the latest matches', jsonb_array_length(r->'matches') = 2 and r->'matches'->0 ?& array['played_at', 'theme', 'mode', 'players', 'place', 'total', 'before', 'change', 'after', 'step']);
	perform pg_temp.must('and the old seasons', r->'seasons' = '[{"season": 1, "final": 620, "peak": 700, "games": 1}]');
	perform pg_temp.must('and nobody else in it', position(pg_temp.who(2) in r::text) = 0);
	r := public.ranked_profile(pg_temp.who(9), 10);
	perform pg_temp.must('a new player has an empty one', r = '{"player": null, "matches": [], "seasons": []}');
	select count(*) into n from public.ranked_rows(array[pg_temp.who(1), pg_temp.who(2), pg_temp.who(9)]);
	perform pg_temp.must('the rows of a match', n = 2);

	-- deleting
	perform pg_temp.must('a player can have everything removed', public.ranked_forget(pg_temp.who(1)) = 2);
	perform pg_temp.must('nothing is left', not exists (select from public.ranked_players where owner = pg_temp.who(1)) and not exists (select from public.ranked_results where owner = pg_temp.who(1)) and not exists (select from public.ranked_seasons where owner = pg_temp.who(1)));
	perform pg_temp.must('others keep theirs', exists (select from public.ranked_results where owner = pg_temp.who(2)));
end $$;
reset role;

-- everybody else: the page's visitors, with or without an account
do $$
declare who text; t text; f regprocedure; n int := 0;
begin
	foreach who in array array['anon', 'authenticated'] loop
		foreach t in array array['ranked_players', 'ranked_matches', 'ranked_results', 'ranked_seasons', 'ranked_queue'] loop
			if has_table_privilege(who, 'public.' || t, 'select, insert, update, delete, truncate, references, trigger') then raise exception 'FAILED % has a right to %', who, t; end if;
			if not (select relrowsecurity from pg_class where oid = ('public.' || t)::regclass) then raise exception 'FAILED row security is off for %', t; end if;
		end loop;
		for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'ranked%' loop
			n := n + 1;
			if has_function_privilege(who, f, 'execute') then raise exception 'FAILED % may call %', who, f; end if;
		end loop;
	end loop;
	if n <> 14 then raise exception 'FAILED seven functions, twice: %', n; end if;
	if exists (select from information_schema.columns where table_schema = 'public' and table_name like 'ranked%' and column_name ~ '(^|_)(name|mail|email|address|ip|agent)(_|$)') then raise exception 'FAILED a column for personal details'; end if;
end $$;

rollback;
select 'ranked: all passed' as result;
