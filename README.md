# Watch lust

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
   Opening it once remembers the person in that browser.

To revoke a link, set a new token for that person:
`update members set token = encode(gen_random_bytes(18), 'hex') where id = 2;`

## Updates

If you set up the database before a change, run the matching `migration-*.sql` once in SQL Editor.

## Portraits

The portraits are cut from `portraits/original.png`: fox = Lena, raccoon = Zsolt, cat = Kitti.
Column order is set by `COLUMN_ORDER` in `index.html` (member ids; currently Kitti, Zsolt, Lena).
