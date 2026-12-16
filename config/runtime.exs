import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# AWS S3 Configuration for all environments. Tests never see real keys,
# even when .env has been loaded into the shell (./dev.sh mix test): a
# test that reached S3 with them would write to the production bucket.
# Tests that need credentials put fake ones in place themselves.
aws_env = fn name -> if config_env() == :test, do: nil, else: System.get_env(name) end

config :ex_aws,
  access_key_id: aws_env.("AWS_ACCESS_KEY_ID"),
  secret_access_key: aws_env.("AWS_SECRET_ACCESS_KEY"),
  region: System.get_env("AWS_REGION") || "us-east-2",
  json_codec: Jason

# Where S3 requests and presigned links go. Unset, AWS S3 in AWS_REGION as
# always. S3_HOST, S3_REGION and S3_SCHEME point them at another
# S3-compatible store: Cloudflare R2 is S3_HOST=<account>.r2.cloudflarestorage.com
# and S3_REGION=auto. Presigned links name the host they were signed for, so
# switching is one deploy, after the objects are copied (reports/rig/cloudflare-plan.md).
s3_region = System.get_env("S3_REGION") || System.get_env("AWS_REGION") || "us-east-2"

config :ex_aws, :s3,
  scheme: System.get_env("S3_SCHEME") || "https://",
  host:
    System.get_env("S3_HOST") || "s3.#{System.get_env("AWS_REGION") || "us-east-2"}.amazonaws.com",
  region: s3_region

config :lumen_viae, :aws_s3_bucket, System.get_env("AWS_S3_BUCKET") || "lumenviae-audio"

# Public assets - meditation set and meditation artwork.
#
# A separate bucket from the audio, and deliberately so: the audio bucket
# holds paid narration and must stay private, while artwork has to be
# served from a stable unsigned URL the app can cache for offline prayer.
# Keeping them apart means a mistake in one bucket's policy cannot expose
# the other. Object reads are public; listing and writing are not.
config :lumen_viae,
       :aws_s3_public_bucket,
       System.get_env("AWS_S3_PUBLIC_BUCKET") || "lumenviae-images"

# Where public assets are read from. Nil means the bucket's own endpoint.
# Only S3 keys are stored in the database, never whole URLs, so putting a
# CDN in front later is this one variable and no data migration.
config :lumen_viae, :public_asset_base_url, System.get_env("PUBLIC_ASSET_BASE_URL")

# Where the Chant Library's recordings and score pages are served from.
# priv/library/chant_library.json holds whole URLs on the public assets
# bucket (LumenViae.Rosary.Library.asset_base/0); set this, with no
# trailing slash, and every one of them is served on this base instead,
# with a new document version so the apps fetch the new copy. Unset, the
# file's URLs are served as they are. Copy the files to the new base first
# (mix lumen_viae.copy_storage): the apps fetch them from here.
config :lumen_viae, :chant_asset_base_url, System.get_env("CHANT_ASSET_BASE_URL")

# How long a presigned audio URL stays valid.
#
# One hour was too short for the iOS offline download, which collects a
# URL for every meditation in one pass and then downloads them serially: on
# a slow connection the last file's URL had expired before its turn came. A
# day covers the longest plausible download and costs nothing, since the
# objects are narration rather than anything sensitive.
#
# S3 signature version 4 caps a presigned URL at seven days; anything larger
# here is rejected by AWS at signing time rather than by us.
config :lumen_viae,
       :audio_url_ttl_seconds,
       String.to_integer(System.get_env("AUDIO_URL_TTL_SECONDS") || "86400")

# ElevenLabs Text-to-Speech Configuration. The voices themselves are the
# :narration_voices list in config.exs; only the key is an environment
# secret. Never read in test, where every request is stubbed and a test
# that needs a key sets its own.
config :lumen_viae,
  eleven_labs_api_key:
    if(config_env() == :test, do: nil, else: System.get_env("ELEVEN_LABS_API_KEY"))

# The token GET /ops/status asks for (bearer). Unset, the route answers 404.
# Tests set their own.
config :lumen_viae,
       :ops_status_token,
       if(config_env() == :test, do: nil, else: System.get_env("OPS_STATUS_TOKEN"))

# The header the proxy in front sets to the caller's address and overwrites
# on the way in (LumenViaeWeb.ClientIP): x-real-ip, which Caddy writes on
# the Droplet (deploy/vm/), unless a host says otherwise.
config :lumen_viae, :client_ip_header, System.get_env("CLIENT_IP_HEADER", "x-real-ip")

# Behind Cloudflare's proxy: read CF-Connecting-IP, but only on requests
# from Cloudflare's published ranges (LumenViaeWeb.ClientIP.Cloudflare).
# Off unless exactly "true".
config :lumen_viae, :client_ip_cloudflare, System.get_env("CLIENT_IP_CLOUDFLARE") == "true"

# The Fly pass-through for iPhones on 4.1 and earlier (deploy/fly-proxy/)
# sends its caller's address with this shared secret; unset, that address is never read (LumenViaeWeb.ClientIP).
config :lumen_viae,
       :fly_proxy_secret,
       if(config_env() == :test, do: nil, else: System.get_env("FLY_PROXY_SECRET"))

# Lets Cloudflare's edge hold the seven library documents for this many
# seconds (s-maxage), with an ETag and 304 for clients
# (LumenViaeWeb.Plugs.LibraryCache). Unset, they stay private, no-store.
case Integer.parse(System.get_env("LIBRARY_EDGE_CACHE_SECONDS") || "") do
  {seconds, ""} when seconds > 0 -> config :lumen_viae, :library_edge_cache_seconds, seconds
  _unset -> :ok
end

# Who to tell about a security problem, served at
# /.well-known/security.txt (SecurityTxtController). Unset, that is a 404.
config :lumen_viae, :security_contact, System.get_env("SECURITY_CONTACT")

# The website's analytics tags (LumenViaeWeb.Components.SiteTags). These ids
# are public: every page shows them. In production each has a default, so to
# turn a tag off set its variable to an EMPTY value; removing the variable
# brings the default back. In development a tag is on only when its variable
# is set, and in tests never.
site_tag = fn name, production_id ->
  default = if config_env() == :prod, do: production_id, else: ""

  case String.trim(System.get_env(name, default)) do
    "" -> nil
    id -> id
  end
end

if config_env() != :test do
  config :lumen_viae, :site_tags,
    cloudflare_token: site_tag.("CLOUDFLARE_ANALYTICS_TOKEN", "6e58919fb3b445f583a209985c08622f"),
    ga_id: site_tag.("GA_MEASUREMENT_ID", "G-JLCXGZZ16H"),
    clarity_id: site_tag.("CLARITY_PROJECT_ID", "zs4bt87j0z"),
    # At localhost only in development, where naming an id asks for it
    on_this_machine: config_env() == :dev
end

# Optional override for the narration pause inserted at paragraph breaks
# (seconds, e.g. "1.5"; ElevenLabs caps break tags at 3s).
case Float.parse(System.get_env("TTS_PARAGRAPH_BREAK_SECONDS") || "") do
  {seconds, _rest} -> config :lumen_viae, :tts_paragraph_break_seconds, seconds
  :error -> :ok
end

# Which Divinum Officium instance assembles the Divine Office texts.
# Unset means the public site; set it to a self-hosted copy's URL to take
# the public site out of the request path entirely.
case System.get_env("DIVINUM_OFFICIUM_BASE_URL") do
  nil -> :ok
  base_url -> config :lumen_viae, :office, base_url: base_url
end

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/lumen_viae start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :lumen_viae, LumenViaeWeb.Endpoint, server: true
end

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  config :lumen_viae, LumenViae.Repo,
    # ssl: true,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "2"),
    # For machines with several cores, consider starting multiple pools of `pool_size`
    # pool_count: 4,
    socket_options: maybe_ipv6

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  # Signs the admin session tokens. TOKEN_SIGNING_SECRET when it is set;
  # otherwise derived from SECRET_KEY_BASE, so a deploy needs no new secret.
  # Derived rather than reused, so a token is never valid as anything the
  # secret key base signs. Rotating either one signs every admin out. An
  # empty value counts as unset, and a short one refuses to boot rather than
  # sign sessions with a guessable key.
  token_signing_secret =
    case System.get_env("TOKEN_SIGNING_SECRET") do
      blank when blank in [nil, ""] ->
        Base.encode64(
          :crypto.mac(:hmac, :sha256, secret_key_base, "lumen_viae admin token signing")
        )

      secret when byte_size(secret) < 32 ->
        raise "TOKEN_SIGNING_SECRET must be at least 32 bytes; generate one with mix phx.gen.secret"

      secret ->
        secret
    end

  config :lumen_viae, :token_signing_secret, token_signing_secret

  host = System.get_env("PHX_HOST") || "example.com"
  port = String.to_integer(System.get_env("PORT") || "4000")

  config :lumen_viae, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  # Recordings at once on each machine (see the Oban config in config.exs).
  # ElevenLabs counts concurrent requests across the whole account, so this
  # times the number of machines is what the plan has to allow.
  if concurrency = System.get_env("ELEVENLABS_CONCURRENCY") do
    config :lumen_viae, Oban,
      queues: [geolocation: 1, elevenlabs: String.to_integer(concurrency), maintenance: 1]
  end

  # Completion analytics look up a rough place for the address a Rosary was
  # prayed from. Set GEOLOCATION_ENABLED=false to turn every lookup off
  # without a deploy - completions carry on being recorded, they just have
  # no place attached.
  geolocation_provider =
    case System.get_env("GEOLOCATION_PROVIDER", "ipapi_co") do
      "ip_api_com" -> :ip_api_com
      _ipapi_co -> :ipapi_co
    end

  config :lumen_viae, :geolocation,
    enabled: System.get_env("GEOLOCATION_ENABLED", "true") == "true",
    provider: geolocation_provider

  config :lumen_viae, LumenViaeWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://hexdocs.pm/bandit/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0},
      port: port,
      # Caddy speaks HTTP/1.1 to the app, so HTTP/2 is never needed
      # here, and leaving it off keeps Bandit's HTTP/2 code unreachable.
      http_2_options: [enabled: false]
    ],
    secret_key_base: secret_key_base,
    check_origin: [
      "https://www.lumenviae.org",
      "https://lumenviae.org",
      # The pass-through for old iPhones (deploy/fly-proxy/) keeps the
      # browser's Origin; drop this with that proxy.
      "https://lumenviae.fly.dev"
    ]

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :lumen_viae, LumenViaeWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://hexdocs.pm/plug/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :lumen_viae, LumenViaeWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.

  # ## Configuring the mailer
  #
  # In production you need to configure the mailer to use a different adapter.
  # Also, you may need to configure the Swoosh API client of your choice if you
  # are not using SMTP. Here is an example of the configuration:
  #
  #     config :lumen_viae, LumenViae.Mailer,
  #       adapter: Swoosh.Adapters.Mailgun,
  #       api_key: System.get_env("MAILGUN_API_KEY"),
  #       domain: System.get_env("MAILGUN_DOMAIN")
  #
  # For this example you need include a HTTP client required by Swoosh API client.
  # Swoosh supports Hackney, Req and Finch out of the box:
  #
  #     config :swoosh, :api_client, Swoosh.ApiClient.Hackney
  #
  # See https://hexdocs.pm/swoosh/Swoosh.html#module-installation for details.
end
