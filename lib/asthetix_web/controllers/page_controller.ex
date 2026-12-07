defmodule AsthetixWeb.PageController do
  use AsthetixWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
