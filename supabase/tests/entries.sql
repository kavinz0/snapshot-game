-- What the table for entries must allow and refuse. Deletes and changes nothing, and undoes its own
-- three entries at the end, so it may run on the real database. An error means that a check failed;
-- the last line answers "entries: all passed".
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

create function pg_temp.entry(match int, seat int, owner text, recipe text default null) returns text language sql as $$
	select format('insert into public.entries (match, seat, owner, map, theme, objective, recipe) values (%L, %s, %L, %L, %L, %L, %L)',
		'00000000-0000-4000-8000-' || lpad(match::text, 12, '0'), seat, owner, 'evergreen', 'golden_hour', 'duck',
		coalesce(recipe, json_build_object('park', 1, 'mode', 'casual', 'at', 12.5, 'pose', repeat('A', 80), 'edit', json_build_object())::text));
$$;
grant execute on all functions in schema pg_temp to public;

-- the match server
set local role service_role;
do $$
declare
	ana text := repeat('a', 64);
	n int;
begin
	execute pg_temp.entry(1, 0, ana);
	execute pg_temp.entry(1, 1, repeat('b', 64));
	execute pg_temp.entry(2, 0, ana);
	perform pg_temp.refused('a second photo from one seat', '23505', pg_temp.entry(1, 0, repeat('c', 64)));
	perform pg_temp.refused('a second photo from one player on another seat', '23505', pg_temp.entry(1, 5, ana));
	perform pg_temp.refused('a ninth seat', '23514', pg_temp.entry(3, 8, ana));
	perform pg_temp.refused('a player code that is not a fingerprint', '23514', pg_temp.entry(3, 0, 'Ana'));
	perform pg_temp.refused('a recipe that is not an object', '23514', pg_temp.entry(3, 0, ana, '[1, 2]'));
	perform pg_temp.refused('a recipe as big as a picture', '23514', pg_temp.entry(3, 0, ana, json_build_object('pose', repeat('A', 9000))::text));
	select count(*) into n from public.entries;
	if n < 3 then raise exception 'FAILED the server reads its entries: % rows', n; end if;
	if not has_table_privilege('service_role', 'public.entries', 'delete') then raise exception 'FAILED a player can have their entries removed'; end if;
	if has_table_privilege('service_role', 'public.entries', 'update, truncate') then raise exception 'FAILED an entry could be changed afterwards'; end if;
end $$;
reset role;

-- everybody else: the page's visitors, with or without an account
do $$
declare who text;
begin
	foreach who in array array['anon', 'authenticated'] loop
		execute format('set local role %I', who);
		perform pg_temp.refused(who || ' reads', '42501', 'select * from public.entries');
		perform pg_temp.refused(who || ' enters', '42501', pg_temp.entry(4, 0, repeat('d', 64)));
		reset role;
		if has_table_privilege(who, 'public.entries', 'select, insert, update, delete, truncate, references, trigger') then raise exception 'FAILED % has a right to the entries', who; end if;
	end loop;
end $$;

-- and what a later migration creates stays closed until it says otherwise
create table public.later (id int);
create function public.later_too() returns int language sql as 'select 1';
do $$
declare who text;
begin
	foreach who in array array['anon', 'authenticated', 'service_role'] loop
		if has_table_privilege(who, 'public.later', 'select, insert, update, delete') then raise exception 'FAILED a new table is open to %', who; end if;
		if has_function_privilege(who, 'public.later_too()', 'execute') then raise exception 'FAILED a new function is open to %', who; end if;
	end loop;
	if not (select relrowsecurity from pg_class where oid = 'public.entries'::regclass) then raise exception 'FAILED row security is off'; end if;
	if exists (select from information_schema.columns where table_schema = 'public' and table_name = 'entries' and column_name ~ '(^|_)(name|mail|email|address|ip|agent)(_|$)') then raise exception 'FAILED a column for personal details'; end if;
end $$;

rollback;
select 'entries: all passed' as result;
