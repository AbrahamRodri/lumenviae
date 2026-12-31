defmodule SignupWeb.Router do
  @moduledoc """
  The router seam: the host app's router calls these two macros, naming its
  own pipelines, and everything below them is Signup's.

      require SignupWeb.Router
      SignupWeb.Router.public_routes(pipe_through: [:browser])
      SignupWeb.Router.organizer_routes(pipe_through: [:browser, :admin])

  Public: `/e/:slug` (event page), `/e/:slug/register` (checkout or
  waitlist), `/t/:token` (ticket), and `/retreat`, a short link to the
  featured event (`config :lumen_viae, Signup, featured_slug: ...`).

  Organizer, under `/organize`: the events, each event's registrations, a
  person, walk-up, check-in (`/check-in/:token` is what a ticket's QR opens),
  the CSV and the printable flyer.
  """

  defmacro public_routes(opts) do
    pipelines = Keyword.fetch!(opts, :pipe_through)

    quote do
      scope "/", SignupWeb do
        pipe_through unquote(pipelines)

        get "/retreat", FeaturedController, :show

        live_session :signup_public,
          root_layout: {SignupWeb.Layouts, :root},
          on_mount: SignupWeb.Host.visitor_hooks() do
          live "/e/:slug", EventLive
          live "/e/:slug/register", RegisterLive
          live "/t/:token", TicketLive
        end
      end
    end
  end

  defmacro organizer_routes(opts) do
    pipelines = Keyword.fetch!(opts, :pipe_through)

    quote do
      scope "/organize", SignupWeb.Organizer do
        pipe_through unquote(pipelines)

        get "/:slug/flyer", FlyerController, :show
        get "/:slug/export.csv", ExportController, :show

        live_session :signup_organizer,
          root_layout: {SignupWeb.Layouts, :root},
          on_mount: SignupWeb.Host.organizer_hooks() do
          live "/", EventsLive
          live "/new", EventFormLive, :new
          live "/:slug", RegistrationsLive
          live "/:slug/edit", EventFormLive, :edit
          live "/:slug/r/:id", PersonLive
          live "/:slug/walk-up", WalkUpLive
          live "/:slug/check-in", CheckInLive, :search
          live "/:slug/check-in/:token", CheckInLive, :scan
        end
      end
    end
  end
end
