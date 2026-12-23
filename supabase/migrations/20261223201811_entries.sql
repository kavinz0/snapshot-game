-- Photos entered for judging. Only the match server reads and writes here, with a secret key that
-- lives in Vercel. Browsers never talk to this database.

-- Supabase opens every new table and function to anonymous visitors. Here nothing is open until a
-- migration says so.
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated, service_role;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated, service_role;
alter default privileges for role postgres in schema public revoke all on functions from anon, authenticated, service_role;
alter default privileges for role postgres revoke execute on functions from public;

create table public.entries (
	id uuid primary key default gen_random_uuid(),
	entered_at timestamptz not null default now(),
	match uuid not null,
	seat smallint not null check (seat between 0 and 7),
	owner text not null check (owner ~ '^[0-9a-f]{64}$'),
	map text not null check (map ~ '^[a-z_]{1,32}$'),
	theme text not null check (theme ~ '^[a-z_]{1,32}$'),
	objective text not null check (objective ~ '^[a-z0-9_]{1,48}$'),
	recipe jsonb not null check (jsonb_typeof(recipe) = 'object' and octet_length(recipe::text) <= 2000),
	unique (match, seat),
	unique (match, owner)
);
create index entries_owner on public.entries (owner);

alter table public.entries enable row level security; -- and no policy: nobody but the server
revoke all on public.entries from public, anon, authenticated, service_role;
grant select, insert, delete on public.entries to service_role;

comment on table public.entries is 'One photo per player and match, entered for judging. No names, no pictures.';
comment on column public.entries.match is 'A random number for each match, so that nobody judges photos from their own match.';
comment on column public.entries.owner is 'SHA-256 of a random code that a browser made up for itself. The code never gets here.';
comment on column public.entries.recipe is 'What it takes to draw the photo again, see scripts/photography/photo_recipe.gd.';
