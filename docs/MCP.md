# The admin MCP server

`/mcp` lets an admin's own Claude do what the console does: read and write
meditations, sets, authors and mysteries, take paintings down and put them
back, edit the Prayer Book, read and undo history, import a CSV, record a meditation, and read the
dashboard's reports. It speaks the Model Context Protocol, and every tool is
an Ash action, so the console and Claude follow the same validations,
policies and version history.

## Connecting Claude

On claude.ai, the Claude apps or the desktop app:

1. Open Settings, Connectors, and choose to add a custom connector.
2. Name it Lumen Viae and give the address `https://www.lumenviae.org/mcp`.
   Leave the client id and secret empty.
3. Choose Connect. The console's login opens: sign in with your own admin
   email and password.
4. Read the page that asks, and choose Connect.

In Claude Code:

```
claude mcp add --transport http lumen-viae https://www.lumenviae.org/mcp
```

then `/mcp` in a session to sign in.

Use the `www` address. The bare domain redirects, and a token is good only
for the address it was issued for.

To disconnect, remove the connector in Claude. To end every connection an
admin has, replace their password (`/admin/admins`): each one is refused from
its next call.

## The tools

| Tools | What they do |
| --- | --- |
| `list_meditations`, `read_meditation`, `create_meditation`, `update_meditation` | Search, read and write meditations |
| `archive_meditations`, `unarchive_meditations` | One or many at once; answers the sets this hides or shows |
| `list_sets`, `read_set`, `create_set`, `update_set` | Search, read and write sets |
| `add_meditation_to_set`, `arrange_set` | Fill a set. `arrange_set` takes the whole list in prayer order, so it adds, moves, replaces and removes |
| `relabel_sets` | The same labels on several sets |
| `list_authors`, `create_author`, `update_author` | Authors |
| `list_mysteries`, `create_mystery`, `update_mystery` | Mysteries |
| `list_paintings`, `remove_artwork`, `list_removed_artwork`, `restore_artwork` | The Images screen |
| `mark_painting_to_replace`, `list_paintings_to_replace`, `unmark_painting_to_replace` | The Images screen's Find better: paintings in use to find a better image for |
| `list_library_paintings`, `update_painting`, `assign_painting`, `unassign_painting` | The apps' own paintings: their credit, and what each is shown with |
| `list_book_prayers`, `read_book_prayer`, `create_book_prayer`, `update_book_prayer` | The Prayer Book's prayers |
| `list_book_topics`, `update_book_topic`, `arrange_book_prayer` | Its topics, and which prayers stand under each |
| `list_book_orders`, `create_book_order`, `update_book_order`, `list_marian_songs`, `update_marian_song` | Its orders of prayer, and the four songs to Mary |
| `list_novenas`, `read_novena`, `create_novena`, `update_novena`, `reword_novena_part` | Its novenas. A novena's words change in its prayer too |
| `read_history`, `restore_version` | The versions of a meditation, set, author, mystery, painting, painting assignment or entry of the Prayer Book |
| `check_import`, `import_meditations` | A CSV (docs/CSV_IMPORT_GUIDE.md). Every row is written or none |
| `record_meditation`, `recording_progress` | Record in one voice, and follow it |
| `spoken_rosary_coverage` | Which Audio Rosary clips each voice has |
| `needs_attention`, `completions_summary` | The dashboard |

**Money.** Recording is billed by ElevenLabs. `import_meditations` is text
only unless told `record: true`, and `record_meditation` answers what it
would record until told `confirm_cost: true`. Both descriptions tell Claude
to ask first.

**Not here on purpose.** Deleting a record for good, uploading an image,
managing admins, and the System screen's jobs stay in the console.

The Prayer Book's tools refuse a change that would break the book (Latin
that no longer pairs, a prayer that is not there), and say which rule. They
write only once the book has been brought into the database, on the
console's Prayer Book page.

A bulk tool changes everything it was given or nothing. A meditation can be
recorded only if a CSV gave it an `audio_filename`, as in the console.

## Who gets in

There is no key to paste and no way in without an admin. Sign-in is OAuth
2.1, served by AshAuthentication's OAuth server
(`LumenViae.Accounts.OauthServer`):

1. Claude registers itself at `/oauth/register`. This is open, as the
   protocol asks, but a client may only be sent back to Claude's own hosts
   (`:oauth_redirect_hosts` in `config/config.exs`) or to the admin's own
   machine, so nobody can pose as Claude and collect an approval. The
   address is checked again each time approval is asked for
   (`LumenViaeWeb.Plugs.KnownRedirect`), because the OAuth server reads a
   local address less strictly than a browser does. A network address may
   register 10 clients in 15 minutes.
2. The admin signs in at `/admin/login` (the same throttle as the console)
   and approves the client at `/oauth/authorize`.
3. Claude holds a one-hour access token and a 30-day refresh token that is
   replaced each time it is used.

Each call to `/mcp` checks the token's signature and address, loads the admin
it names, and asks whether the connection still stands
(`LumenViaeWeb.Plugs.RequireLiveConnection`). The tool then runs with that
admin as the Ash actor. The console's cookie opens nothing at `/mcp`, and an
MCP token opens nothing in the console.

The signing secret is derived from the one that signs console sessions
(`LumenViae.Accounts.Secrets`), so there is nothing new to set in production.
Changing `TOKEN_SIGNING_SECRET` or `SECRET_KEY_BASE` ends every connection.

A registered client nobody approved stays as a row in `oauth_clients`. It
opens nothing. Spent codes and dead refresh tokens are deleted by
`AshAuthentication.Oauth2Server.Supervisor`.

The site's Content-Security-Policy is report-only and says `form-action
'self'`. Before enforcing it, let `/oauth/authorize` send its form's answer
to the hosts above, or the browser will block the approval.

## Adding a tool

- One action on one record: a `tool` in `LumenViae.Rosary`'s `tools` block.
  Every input the action accepts is offered, so give the action an accept
  list fit to show.
- Anything wider: a generic action on a resource in `LumenViae.Console`,
  calling `LumenViae.Rosary` or a curation service as `context.actor`.
  Return an `Ash.Error` such as `InvalidArgument` for a mistake; anything
  else reaches Claude as "unexpected error".
- Describe it for someone who cannot see the console, say what it cannot
  undo, and add it to the list in `test/lumen_viae_web/mcp_tools_test.exs`
  and the table above.

`test/support/mcp.ex` connects a client and calls a tool over HTTP, as Claude
does.
