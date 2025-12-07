defmodule AdboxWeb.Router do
  use AdboxWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {AdboxWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", AdboxWeb do
    pipe_through [:browser]
    live "/", CampaignLive.Index, :index
    live "/campaigns/new", CampaignLive.Index, :new
    live "/campaigns/:id/edit", CampaignLive.Index, :edit
    live "/campaigns/:id", CampaignLive.Show, :show
  end

  # Other scopes may use custom stacks.
  # scope "/api", AdboxWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard in development
  if Application.compile_env(:adbox, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: AdboxWeb.Telemetry
    end
  end
end
