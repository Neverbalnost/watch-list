# Watchlust

A shared watch list for Lena, Zsolt and Kitti. Add movies and books, tick what you've seen.
Live at https://neverbalnost.github.io/watch-list/

Without settings the page runs in **demo mode**: the data stays in your own browser only.

## Setup (once)

1. Create a free project at https://supabase.com.
2. Open **SQL Editor**, paste all of `supabase-schema.sql`, and run it.
3. In `index.html`, fill in `SUPABASE_URL` and `SUPABASE_ANON_KEY`
   (Supabase: Project settings > API). The anon key is meant to be public;
   the tables can only be reached through the functions, which check each person's token.
4. Get everyone's link: in SQL Editor run
   `select id, name, token from members order by id;`
   The link for each person is `https://neverbalnost.github.io/watch-list/#t=<token>`.
   On first visit the page asks them to choose a username and password.
   After that the link stops working and they sign in with those.

To reset someone's password, see the comment at the end of `migration-3-login.sql`.

## Updates

If you set up the database before a change, run the matching `migration-*.sql` once in SQL Editor.

## Keeping the database awake

Supabase pauses free projects after about a week of low activity. The workflow in
`.github/workflows/keep-awake.yml` queries the database four times a day to prevent that.
If a run fails, the project may be paused: open it in the Supabase dashboard and click **Resume project**.
If you change the Supabase URL or key in `index.html`, change it in the workflow too.

## Portraits

The portraits are cut from `portraits/original.png`: fox = Lena, raccoon = Zsolt, cat = Kitti.
Column order is set by `COLUMN_ORDER` in `index.html` (member ids; currently Kitti, Zsolt, Lena).
