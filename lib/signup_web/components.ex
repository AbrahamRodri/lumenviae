defmodule SignupWeb.Components do
  @moduledoc "The few pieces Signup's pages share: flash, banner, fields, status, QR."
  use Phoenix.Component

  alias SignupWeb.Format

  attr :flash, :map, required: true

  def flash_group(assigns) do
    ~H"""
    <div :if={msg = Phoenix.Flash.get(@flash, :info)} class="su-flash" role="status">{msg}</div>
    <div :if={msg = Phoenix.Flash.get(@flash, :error)} class="su-flash error" role="alert">{msg}</div>
    """
  end

  attr :event, :map, required: true

  def banner(assigns) do
    ~H"""
    <div class="su-banner" aria-hidden="true">{Format.wordmark(@event)}</div>
    """
  end

  attr :field, Phoenix.HTML.FormField, required: true
  attr :label, :string, required: true
  attr :type, :string, default: "text"
  attr :hint, :string, default: nil
  attr :rest, :global, include: ~w(autocomplete inputmode placeholder required min max step)

  def input(assigns) do
    assigns = assign(assigns, :errors, Enum.map(assigns.field.errors, &translate_error/1))

    ~H"""
    <label class="su-field">
      <span>{@label} <span :if={@hint} class="su-hint">{@hint}</span></span>
      <textarea :if={@type == "textarea"} id={@field.id} name={@field.name} {@rest}>{Phoenix.HTML.Form.normalize_value("textarea", @field.value)}</textarea>
      <input
        :if={@type != "textarea"}
        type={@type}
        id={@field.id}
        name={@field.name}
        value={Phoenix.HTML.Form.normalize_value(@type, @field.value)}
        {@rest}
      />
      <span :for={error <- @errors} class="su-error">{error}</span>
    </label>
    """
  end

  @doc "Field errors after the form was submitted, as plain text."
  def translate_error({msg, opts}) do
    Enum.reduce(opts, msg, fn {key, value}, acc ->
      String.replace(acc, "%{#{key}}", fn _ -> to_string(value) end)
    end)
  end

  attr :registration, :map, required: true

  def status(assigns) do
    ~H"""
    <span class="nowrap"><span class={["su-dot", @registration.status]}></span>{Format.status(
      @registration
    )}</span>
    """
  end

  attr :text, :string, required: true
  attr :label, :string, required: true
  attr :color, :string, default: "#0D1730"

  @doc "A QR code as inline SVG, drawn on the server."
  def qr(assigns) do
    svg =
      assigns.text
      |> EQRCode.encode(:m)
      |> EQRCode.svg(color: assigns.color, viewbox: true, shape: "square")

    assigns = assign(assigns, :svg, svg)

    ~H"""
    <div role="img" aria-label={@label}>{Phoenix.HTML.raw(@svg)}</div>
    """
  end
end
