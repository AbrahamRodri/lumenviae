defmodule LumenViaeWeb.Live.Admin.Images.Painting do
  @moduledoc """
  One painting of the apps' library: its picture, focal point and credit
  in the artwork panel (`LumenViaeWeb.Live.Admin.ArtworkEditing`), what the
  apps show it with, and its history.

  Taking the picture down is on the Images page, with every other
  painting's, so there is one list of what was removed.
  """
  use LumenViaeWeb, :live_view

  alias LumenViae.Rosary
  alias LumenViae.Rosary.PaintingSubjects
  alias LumenViaeWeb.Live.Admin.ArtworkEditing
  alias LumenViaeWeb.Live.Admin.History

  @artwork_events ArtworkEditing.events()

  def mount(%{"id" => id}, _session, socket) do
    painting = Rosary.get_painting!(id, actor: socket.assigns.current_admin)

    {:ok,
     socket
     |> assign(:page_title, painting.name)
     |> assign(:subjects, subjects_by_kind())
     |> assign_painting(painting)
     |> ArtworkEditing.setup(painting, artwork_config())}
  end

  def handle_event(event, params, socket) when event in @artwork_events do
    ArtworkEditing.handle(event, params, socket)
  end

  def handle_event("assign", %{"assignment" => params}, socket) do
    painting = socket.assigns.painting
    shown_before = shown_with(params["subject"], socket)

    case AshPhoenix.Form.submit(socket.assigns.assignment_form,
           params: Map.put(params, "painting_name", painting.name)
         ) do
      {:ok, assignment} ->
        {:noreply,
         socket
         |> put_flash(:info, assigned_message(assignment, shown_before))
         |> assign_painting(painting)}

      {:error, form} ->
        {:noreply,
         socket
         |> put_flash(:error, "Could not save it: the reasons are beside the fields.")
         |> assign(:assignment_form, form)}
    end
  end

  def handle_event("unassign", %{"id" => id}, socket) do
    assignment = Enum.find(socket.assigns.assignments, &(to_string(&1.id) == id))

    case assignment &&
           Rosary.unassign_painting(assignment, actor: socket.assigns.current_admin) do
      {:ok, _assignment} ->
        {:noreply,
         socket
         |> put_flash(
           :info,
           "#{PaintingSubjects.label(assignment.subject)} now shows the painting the app carries."
         )
         |> assign_painting(socket.assigns.painting)}

      nil ->
        {:noreply, assign_painting(socket, socket.assigns.painting)}

      {:error, error} ->
        {:noreply,
         put_flash(socket, :error, "Could not take it off: " <> Rosary.error_summary(error))}
    end
  end

  def handle_event("restore_version", %{"id" => version_id}, socket) do
    case History.restore(socket, socket.assigns.painting, version_id) do
      {:ok, painting} ->
        {:noreply,
         socket
         |> put_flash(:info, "Version restored")
         |> assign_painting(painting)
         |> ArtworkEditing.setup_record(painting)}

      {:error, message} ->
        {:noreply, put_flash(socket, :error, message)}
    end
  end

  defp artwork_config do
    %{
      scope: :painting,
      upload_id: & &1.name,
      noun: "Painting",
      ensure: fn painting, _opts -> {:ok, painting} end,
      record_artwork: &Rosary.update_painting_artwork/3,
      update_metadata: &Rosary.update_painting/3,
      metadata_form: fn painting, opts ->
        Rosary.form_to_update_painting(painting, [as: "artwork"] ++ opts)
      end,
      saved: fn socket, painting -> assign_painting(socket, painting) end
    }
  end

  defp assign_painting(socket, painting) do
    actor = socket.assigns.current_admin

    assignments =
      [actor: actor]
      |> Rosary.list_painting_assignments!()
      |> Enum.filter(&(&1.painting_name == painting.name))

    socket
    |> assign(:painting, painting)
    |> assign(:assignments, assignments)
    |> assign(
      :assignment_form,
      to_form(Rosary.form_to_assign_painting(as: "assignment", actor: actor))
    )
    |> History.assign_history(painting)
  end

  # The painting a subject had before this one, so the curator is told what
  # was replaced.
  defp shown_with(subject, socket) do
    [actor: socket.assigns.current_admin]
    |> Rosary.list_painting_assignments!()
    |> Enum.find_value(&if(&1.subject == subject, do: &1.painting_name))
  end

  defp assigned_message(%{painting_name: now} = assignment, before) when before in [nil, now],
    do: "#{PaintingSubjects.label(assignment.subject)} is shown with this painting."

  defp assigned_message(assignment, before),
    do:
      "#{PaintingSubjects.label(assignment.subject)} is shown with this painting, not #{before}."

  defp subjects_by_kind do
    PaintingSubjects.all()
    |> Enum.group_by(fn {subject, _label} -> subject |> String.split(":") |> hd() end)
    |> then(fn groups ->
      for kind <- PaintingSubjects.kinds(),
          do: {PaintingSubjects.kind_label(kind), Map.get(groups, kind, [])}
    end)
  end

  @doc "How an assignment frames the painting in its place, in words."
  def framing(%{focal_x: nil}), do: "Framed as set above"

  def framing(%{focal_x: x, focal_y: y}),
    do: "Framed for this place: #{round(x * 100)}% across, #{round(y * 100)}% down"
end
