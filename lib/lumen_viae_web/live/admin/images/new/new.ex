defmodule LumenViaeWeb.Live.Admin.Images.New do
  @moduledoc """
  Adds a painting to the apps' library by name. Its picture, credit and
  what it is shown with are set on its own page
  (`LumenViaeWeb.Live.Admin.Images.Painting`), which this one leads to.
  """
  use LumenViaeWeb, :live_view

  alias LumenViae.Rosary

  def mount(_params, _session, socket) do
    form = Rosary.form_to_create_painting(as: "painting", actor: socket.assigns.current_admin)

    {:ok, socket |> assign(:page_title, "New painting") |> assign(:form, to_form(form))}
  end

  def handle_event("create_painting", %{"painting" => params}, socket) do
    case AshPhoenix.Form.submit(socket.assigns.form, params: params) do
      {:ok, painting} ->
        {:noreply,
         socket
         |> put_flash(:info, "#{painting.name} added. Upload its picture below.")
         |> push_navigate(to: "/admin/images/paintings/#{painting.id}")}

      {:error, form} ->
        {:noreply, assign(socket, :form, form)}
    end
  end
end
