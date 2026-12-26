defmodule LumenViae.Rosary.Completion.HowPrayed do
  @moduledoc """
  Sets what both ways of recording a completion take from the caller: the
  set, the form, the category, the app version and whether it was prayed
  aloud.

  A caller that names no form gets the default, a meditation set, so every
  client from before the forms existed records exactly what it always did.
  That form needs its set, with one exception: a set built into an app, which
  this server has never had and so has no id for. It is recorded when the
  caller says both `form: "meditation_set"` and the category; a caller that
  says less has left its set out, and is told so. Every other form may carry
  a set (a set prayed as the Scriptural Rosary keeps its set) and does not
  need to.

  The category is kept only without a set, because a set has its own and the
  two could disagree. The chaplet of the Seven Sorrows has one category, so
  that form sets it whatever the caller said. The app version is kept only in the shape
  `LumenViae.Rosary.AppVersion` allows.
  """
  use Ash.Resource.Change

  alias Ash.Error.Changes.Required
  alias LumenViae.Rosary.AppVersion
  alias LumenViae.Rosary.CompletionForms

  @impl true
  def change(changeset, _opts, _context) do
    arg = &Ash.Changeset.get_argument(changeset, &1)
    form = arg.(:form) || CompletionForms.default()
    set_id = arg.(:meditation_set_id)

    changeset
    |> Ash.Changeset.change_attributes(%{
      meditation_set_id: set_id,
      form: form,
      category: category(form, set_id, arg.(:category)),
      app_version: AppVersion.clean(arg.(:app_version)),
      prayed_aloud: arg.(:prayed_aloud)
    })
    |> require_set(set_id, arg.(:form), arg.(:category))
  end

  defp category("seven_sorrows", nil, _any), do: "seven_sorrows"
  defp category(_form, nil, category), do: category
  defp category(_form, _set_id, _category), do: nil

  # Told apart by what the caller said, not by the default it was given.
  defp require_set(changeset, nil, form, category) do
    default = CompletionForms.default()

    if is_nil(form) or (form == default and is_nil(category)) do
      Ash.Changeset.add_error(
        changeset,
        Required.exception(
          field: :meditation_set_id,
          type: :argument,
          resource: changeset.resource
        )
      )
    else
      changeset
    end
  end

  defp require_set(changeset, _set_id, _form, _category), do: changeset
end
