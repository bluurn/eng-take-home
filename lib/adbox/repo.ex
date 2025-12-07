defmodule Adbox.Repo do
  use Ecto.Repo,
    otp_app: :adbox,
    adapter: Ecto.Adapters.Postgres
end
