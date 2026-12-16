# The Fly pass-through

Installed iPhones on 4.1 and earlier call `https://lumenviae.fly.dev/api`
and `/api/office` directly, not `www.lumenviae.org`. Production runs on the
DigitalOcean Droplet (deploy/vm), and the Fly app `lumenviae` is only
this folder: one small Caddy machine that forwards every request to
`https://www.lumenviae.org`, so those iPhones get current content and their
Rosary completions land in the Droplet's database. Abraham, 5 November
2026: "yes, proxy". iPhone 4.2 calls `www.lumenviae.org` itself; once no
installed iPhone is older, the app can go.

- `Caddyfile`: every method, path, query, header and body passed on with
  `Host: www.lumenviae.org`. Redirects go back to the caller as they are,
  never followed. `/_proxy/up` answers `ok` for Fly's machine check and
  says nothing about the Droplet, so a Droplet blip does not take the proxy
  off Fly's router. `/healthz` is the Droplet's own, passed through.
- `Dockerfile`: stock Caddy 2.10.2, pinned by digest, with the Caddyfile.
- `fly.toml`: the app `lumenviae`, `dfw`, one `shared-cpu-1x` 256MB machine,
  always on (no cold start), bluegreen so the switch drops nothing.

## The caller's address

Behind the proxy, every request reaches the Droplet from Fly's address, and
Caddy there writes that into `X-Real-IP`. The proxy also sends the caller's
`Fly-Client-IP` as `X-LV-Client-IP`, with `X-LV-Proxy-Secret`, a secret held
in two places: the Fly secret `FLY_PROXY_SECRET` of `lumenviae` and the same
name in the Droplet's `/srv/lumenviae/.env`. `LumenViaeWeb.ClientIP` believes
`X-LV-Client-IP` only when the secret matches (32 characters or more; unset,
it is never read). The proxy overwrites both headers, so neither a caller of
`lumenviae.fly.dev` nor one of `www.lumenviae.org` can choose them. Without
it, a proxied Rosary would be placed at Fly's proxy, and every old iPhone
would share one address for the completion rate limit.

## Deploying it

Never by CI: no workflow names this folder. A change to it is deployed from
Abraham's own Fly login, at the repository root:

```
fly deploy --config deploy/fly-proxy/fly.toml --local-only
curl -s https://lumenviae.fly.dev/healthz    # the Droplet's commit
```

## Retiring it

This proxy is the one thing Lumen Viae still runs on Fly.io (Abraham, 16
December 2026: keep it for the old iPhones, and nothing else on Fly). Once
no installed iPhone is older than 4.2, take it away in one change:

- `fly apps destroy lumenviae`, from Abraham's own Fly login;
- delete this folder;
- drop `https://lumenviae.fly.dev` from `check_origin` and the
  `FLY_PROXY_SECRET` setting in `config/runtime.exs`, the pass-through in
  `LumenViaeWeb.ClientIP` and its tests, and `FLY_PROXY_SECRET` from the
  Droplet's `.env` and `deploy/vm/env.example`;
- remove the proxy's line from the privacy policy, README.md,
  docs/PROD_ACCESS.md, docs/IOS_API_CONTRACT.md and docs/ANDROID_API.md.
