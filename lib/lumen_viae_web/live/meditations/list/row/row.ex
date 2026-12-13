defmodule LumenViaeWeb.Live.Meditations.List.Row do
  @moduledoc """
  One meditation as a table row: selection checkbox, status columns,
  actions, and an expansion holding the text itself.

  Stateless; events are handled by the parent LiveView.
  """
  use LumenViaeWeb, :html

  alias LumenViae.CentralTime
  alias LumenViae.Rosary
  alias LumenViae.Rosary.Categories

  attr :meditation, :map, required: true
  attr :expanded, :boolean, default: false
  attr :selected, :boolean, default: false

  def meditation_row(assigns) do
    ~H"""
    <tr class={[@expanded && "bg-admin-sunken", @selected && "bg-navy/[0.03]"]}>
      <td class="w-8">
        <input
          type="checkbox"
          checked={@selected}
          phx-click="toggle_selected"
          phx-value-id={@meditation.id}
          aria-label={"Select meditation #{@meditation.id}"}
          class="size-4 accent-navy cursor-pointer align-middle"
        />
      </td>

      <td>
        <div class="flex items-start gap-2">
          <button
            type="button"
            phx-click="toggle_meditation"
            phx-value-id={@meditation.id}
            class="mt-0.5 text-admin-ink-faint hover:text-admin-ink shrink-0"
            aria-label={if @expanded, do: "Collapse meditation", else: "Read meditation"}
          >
            <span
              class={[
                if(@expanded, do: "hero-chevron-down", else: "hero-chevron-right"),
                "size-4 block"
              ]}
              aria-hidden="true"
            />
          </button>
          <div class="min-w-0">
            <.link
              navigate={"/admin/meditations/#{@meditation.id}/edit"}
              class="font-medium text-admin-ink hover:text-navy hover:underline"
            >
              {@meditation.mystery.name}
            </.link>
            <p class="text-[0.8125rem] text-admin-ink-soft truncate max-w-md">
              {Categories.label(@meditation.mystery.category)}<span :if={own_title?(@meditation)}> · {@meditation.title}</span>
            </p>
          </div>
        </div>
      </td>

      <td>
        <p :if={@meditation.author} class="text-admin-ink">{@meditation.author}</p>
        <p :if={is_nil(@meditation.author)} class="text-admin-ink-faint">No author</p>
        <p
          :if={@meditation.source}
          class="text-[0.8125rem] text-admin-ink-soft truncate max-w-[16rem]"
        >
          {@meditation.source}
        </p>
      </td>

      <td class="max-w-[18rem]">
        <p
          :for={set <- @meditation.meditation_sets}
          class="text-[0.8125rem] text-admin-ink-soft truncate"
          title={"In set: #{set.name}"}
        >
          {set.name}
        </p>
        <.admin_badge :if={@meditation.meditation_sets == []} tone="amber">
          Not in a set
        </.admin_badge>
      </td>

      <%!-- One cell says how the meditation stands, and stays quiet when
            nothing is wrong: a badge only for what needs doing. --%>
      <td>
        <div class="flex flex-wrap items-center gap-1">
          <.admin_badge :if={@meditation.archived_at} tone="red">Archived</.admin_badge>
          <.admin_badge :if={@meditation.audio_url in [nil, ""]} tone="amber">No audio</.admin_badge>
          <p
            :if={is_nil(@meditation.archived_at) and @meditation.audio_url not in [nil, ""]}
            class="inline-flex items-center gap-1.5 text-[0.8125rem] text-admin-ink-soft whitespace-nowrap"
            title={@meditation.audio_url}
          >
            <i class="size-1.5 rounded-full bg-positive" aria-hidden="true"></i> Live, narrated
          </p>
        </div>
      </td>

      <td>
        <div class="flex items-center justify-end gap-0.5">
          <.link
            navigate={"/admin/meditations/#{@meditation.id}/edit"}
            class="admin-btn admin-btn-ghost"
          >
            Edit
          </.link>

          <button
            :if={@meditation.archived_at}
            type="button"
            phx-click="unarchive_meditation"
            phx-value-id={@meditation.id}
            class="admin-btn admin-btn-ghost"
          >
            Restore
          </button>
          <button
            :if={is_nil(@meditation.archived_at)}
            type="button"
            phx-click="archive_meditation"
            phx-value-id={@meditation.id}
            data-confirm="Archive this meditation? It will be hidden from the public site, along with any meditation set that contains it. You can restore it at any time."
            class="admin-btn admin-btn-ghost !px-2"
            title="Archive"
            aria-label="Archive meditation"
          >
            <span class="hero-archive-box size-4" aria-hidden="true" />
          </button>

          <button
            type="button"
            phx-click="delete_meditation"
            phx-value-id={@meditation.id}
            data-confirm="Permanently delete this meditation? This cannot be undone - archiving is usually the safer choice."
            class="admin-btn admin-btn-ghost !px-2 hover:!text-danger"
            title="Delete"
            aria-label="Delete meditation"
          >
            <span class="hero-trash size-4" aria-hidden="true" />
          </button>
        </div>
      </td>
    </tr>

    <tr :if={@expanded} class="bg-admin-sunken">
      <td colspan="6" class="pt-0">
        <div class="pl-14 pr-2 pb-3 max-w-3xl">
          <p class="whitespace-pre-wrap text-admin-ink leading-relaxed">
            {@meditation.content}
          </p>
          <dl class="flex flex-wrap gap-x-6 gap-y-1 mt-3 text-xs text-admin-ink-faint">
            <div :if={@meditation.source}>
              <dt class="inline admin-eyebrow">Source</dt>
              <dd class="inline ml-1">{@meditation.source}</dd>
            </div>
            <div :if={@meditation.audio_url not in [nil, ""]}>
              <dt class="inline admin-eyebrow">Audio file</dt>
              <dd class="inline ml-1">{@meditation.audio_url}</dd>
            </div>
            <div :if={@meditation.audio_url not in [nil, ""]}>
              <dt class="inline admin-eyebrow">Voices</dt>
              <dd class="inline ml-1">{narration_voices(@meditation)}</dd>
            </div>
            <div :if={@meditation.tts_annotations != []}>
              <dt class="inline admin-eyebrow">Narration pauses</dt>
              <dd class="inline ml-1">{length(@meditation.tts_annotations)}</dd>
            </div>
            <div>
              <dt class="inline admin-eyebrow">Added</dt>
              <dd class="inline ml-1">
                {Calendar.strftime(@meditation.inserted_at, "%b %-d, %Y")}
              </dd>
            </div>
            <div>
              <dt class="inline admin-eyebrow">Updated</dt>
              <dd class="inline ml-1">{CentralTime.format(@meditation.updated_at)}</dd>
            </div>
          </dl>
        </div>
      </td>
    </tr>
    """
  end

  # A title worth printing: one that says more than the mystery's name.
  defp own_title?(%{title: title, mystery: mystery}),
    do: title not in [nil, "", mystery.name]

  # Which voices have recorded this meditation, or a plain "none" for a
  # filename with no object behind it yet (an import whose audio failed, or
  # a set awaiting regeneration).
  defp narration_voices(meditation) do
    case Rosary.meditation_narrations(meditation) do
      [] -> "none"
      narrations -> Enum.map_join(narrations, ", ", & &1.voice.slug)
    end
  end
end
