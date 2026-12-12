defmodule LumenViaeWeb.Mcp do
  @moduledoc """
  What the MCP server at `/mcp` tells a connecting model about itself. The
  tools are declared on the domains (`LumenViae.Rosary`,
  `LumenViae.Curation`); see docs/MCP.md.
  """

  @doc "The server's instructions, sent once as a client connects."
  def instructions(_opts) do
    """
    Lumen Viae's admin console: the meditations, meditation sets, authors, \
    mysteries and paintings behind the Lumen Viae Rosary site and apps. \
    Changes are live at once and recorded under the signed-in admin; \
    read_history and restore_version undo an edit.

    A set is prayed in order, five meditations long (seven for the Seven \
    Sorrows). The public sees a set only while it has a meditation and none \
    of its meditations is archived, so archiving one hides every set it is in.

    Meditation texts are verbatim public-domain writing: never invent, \
    paraphrase or modernise one. Recordings cost money: record_meditation and \
    import_meditations record only when the admin has asked for it.
    """
  end
end
