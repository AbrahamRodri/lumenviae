defmodule LumenViaeWeb.InvitationHTML do
  @moduledoc """
  The page an invitation to pray opens without the app
  (`LumenViaeWeb.InvitationController`), and its words in English and
  Spanish.
  """
  use LumenViaeWeb, :html

  alias LumenViae.Rosary.Categories
  alias LumenViaeWeb.Components.MysteryPainting
  alias LumenViaeWeb.PageMeta

  embed_templates "invitation_html/*"

  # The mysteries' names in Spanish, as the app has them
  @spanish %{
    "joyful" => "Los Misterios Gozosos",
    "sorrowful" => "Los Misterios Dolorosos",
    "glorious" => "Los Misterios Gloriosos",
    "luminous" => "Los Misterios Luminosos",
    "seven_sorrows" => "Los Siete Dolores de María"
  }

  @doc "The page's words."
  def words(:es) do
    %{
      kicker: "Te han invitado a rezar",
      rosary: "El Santo Rosario",
      scriptural: "El Rosario bíblico: un versículo de la Escritura por cada avemaría",
      aloud: "El Rosario en audio: una voz guía cada oración",
      meditations: "Con una meditación antes de cada misterio",
      set: "Con las meditaciones de",
      intention: "Por esta intención",
      ahead: "Se reza en común el",
      past: "Se rezó en común el",
      zone: "En tu propia zona horaria",
      app:
        "Lumen Viae reza el Rosario contigo en tu iPhone. Es gratis y no necesitas una cuenta.",
      again: "Cuando la tengas, abre de nuevo este enlace e irás directamente a este Rosario.",
      open: "Ya tengo la app",
      here: "Rezarlo en esta página web",
      badge: %{src: "/images/app/app-store-badge-es.svg", alt: "Descárgalo en el App Store"},
      no_script: "La intención y la hora solo se muestran con JavaScript activado.",
      private: "La intención y la hora van solo en el enlace. Este sitio no las recibe."
    }
  end

  def words(_en) do
    %{
      kicker: "You are invited to pray",
      rosary: "The Holy Rosary",
      scriptural: "The Scriptural Rosary: a verse of Scripture for every Hail Mary",
      aloud: "The Audio Rosary: a voice leads every prayer",
      meditations: "With a meditation before each mystery",
      set: "With the meditations of",
      intention: "For this intention",
      ahead: "Prayed together on",
      past: "Was prayed together on",
      zone: "In your own time zone",
      app:
        "Lumen Viae prays the Rosary with you on your iPhone. It is free and needs no account.",
      again: "Once you have it, open this link again and it goes straight to this Rosary.",
      open: "I have the app",
      here: "Pray it on this website",
      badge: %{src: "/images/app/app-store-badge.svg", alt: "Download on the App Store"},
      no_script: "The intention and the hour show only with JavaScript on.",
      private: "The intention and the hour are in the link alone. This site never receives them."
    }
  end

  @doc "What is prayed: the mysteries with their article, or the Rosary."
  def title(nil, _lang, t), do: t.rosary
  def title(category, :es, _t), do: Map.fetch!(@spanish, category)
  def title(category, _en, _t), do: "The " <> Categories.devotion_title(category)

  @doc "How it is prayed, in one line, or nil when the link did not say."
  def form_line(:meditations, %{name: name}, t), do: "#{t.set} #{name}"
  def form_line(nil, _set, _t), do: nil
  def form_line(form, _set, t), do: Map.fetch!(t, form)

  @doc """
  The same path in the app's own scheme, for a browser inside another app,
  which opens no universal link. Nil when the link named nothing to open.
  """
  def app_path(category, form, set) when is_binary(category) and not is_nil(form) do
    "lumenviae://pray-together/#{category}/#{form_word(form, set)}"
  end

  def app_path(_category, _form, _set), do: nil

  defp form_word(:meditations, nil), do: "app"
  defp form_word(:meditations, set), do: set.id
  defp form_word(form, _set), do: form

  @doc "Where it can be prayed on the site."
  def here_path(_category, %{id: id}), do: ~p"/meditation-sets/#{id}/pray"
  def here_path(nil, _set), do: ~p"/"
  def here_path(category, _set), do: ~p"/mysteries/#{category}"

  @doc "The picture a message shows beside the link."
  def preview_image(category) do
    (category && PageMeta.category_image(category)) || PageMeta.default_image()
  end
end
