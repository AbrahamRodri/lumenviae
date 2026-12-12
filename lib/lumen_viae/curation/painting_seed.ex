defmodule LumenViae.Curation.PaintingSeed do
  @moduledoc """
  Puts the paintings the iOS app carries into the painting library: their
  files in the public assets bucket, then a row for each and for what the
  app shows with it.

  `priv/library/paintings.json` lists them, read once from the app: each
  painting's name, its file in the app's asset catalogue, the key it is
  stored at, its size, its framing, its description and its credit; and
  each subject with the painting the app hangs over it. After the first
  run the library is edited in the console, not in that file.

  Two steps, because the files are on a Mac and the database is not:

    * `upload/2`, from a checkout beside the iOS repository
      (`mix lumen_viae.upload_paintings`). Each file must be the one listed,
      byte for byte, so nothing unexpected becomes public. What the bucket
      already holds is not uploaded again.
    * `seed/1`, on the server (`LumenViae.Release.seed_paintings/1`). A
      painting is added only with its file in the bucket. A name or a
      subject already in the library is left as it is, so a second run
      never undoes an edit.

  Both take `dry_run: true`, which changes nothing.
  """

  alias LumenViae.AshOpts
  alias LumenViae.Curation.ArtworkUpload
  alias LumenViae.Images.Variants
  alias LumenViae.Rosary
  alias LumenViae.Storage.S3

  @type result :: {:ok | :skipped | :error, String.t()}

  @credit ~w(alt title artist year source_url license focal_x focal_y)

  @doc "The paintings and assignments listed in `priv/library/paintings.json`."
  @spec manifest() :: %{String.t() => [map]}
  def manifest do
    :lumen_viae
    |> Application.app_dir("priv/library/paintings.json")
    |> File.read!()
    |> Jason.decode!()
  end

  @doc """
  Uploads every listed painting in `source`, the app's `Assets.xcassets`,
  with its display variants. `{:error, problems}`, with nothing uploaded,
  when a file is missing or is not the one listed. A dry run checks every
  file and asks the bucket nothing.

  Options: `:dry_run`, and `:manifest` in place of the committed one.
  """
  @spec upload(Path.t(), keyword) :: {:ok, [result]} | {:error, [String.t()]}
  def upload(source, opts \\ []) do
    %{"paintings" => paintings} = opts[:manifest] || manifest()

    case Enum.flat_map(paintings, &problem(&1, source)) do
      [] -> {:ok, Enum.map(paintings, &upload_one(&1, source, opts[:dry_run]))}
      problems -> {:error, problems}
    end
  end

  defp problem(painting, source) do
    %{"name" => name, "file" => file, "key" => key, "width" => width, "height" => height} =
      painting

    with {:ok, binary} <- File.read(Path.join(source, file)),
         {:ok, %{key: ^key, info: %{width: ^width, height: ^height}}} <- prepare(binary, name) do
      []
    else
      {:ok, _other} -> ["#{name}: #{file} is not the file listed"]
      {:error, reason} when is_atom(reason) -> ["#{name}: #{file} cannot be read (#{reason})"]
      {:error, message} -> ["#{name}: #{message}"]
    end
  end

  # The app already shows these as they are, however small.
  defp prepare(binary, name),
    do: ArtworkUpload.prepare(binary, :painting, name, carried_by_app: true)

  defp upload_one(%{"key" => key} = painting, _source, true),
    do: {:ok, "#{key} and #{length(variant_keys(painting))} smaller copies"}

  defp upload_one(%{"key" => key} = painting, source, _dry_run) do
    with {:ok, missing} when missing != [] <- missing([key | variant_keys(painting)]),
         binary = File.read!(Path.join(source, painting["file"])),
         {:ok, _key} <- store_original(binary, key, key in missing),
         {:ok, widths} <- ArtworkUpload.store_variants(binary, key),
         true <- widths == widths(painting) do
      {:ok, key}
    else
      {:ok, []} -> {:skipped, key}
      false -> {:error, "#{key}: a smaller copy could not be stored; run again"}
      {:error, reason} -> {:error, "#{key}: #{inspect(reason)}"}
    end
  end

  defp store_original(binary, key, true), do: S3.upload_public(binary, key)
  defp store_original(_binary, key, false), do: {:ok, key}

  @doc """
  Adds every listed painting whose file is in the bucket, then every listed
  assignment. Returns one result for each: `:ok` for added, `:skipped` for
  one the library already had, `:error` for one refused.

  A dry run asks the bucket and the database, and writes nothing. Takes
  `:dry_run`, `:manifest`, and `:actor` or `:authorize?`.
  """
  @spec seed(keyword) :: [result]
  def seed(opts \\ []) do
    %{"paintings" => paintings, "assignments" => assignments} = opts[:manifest] || manifest()
    ash_opts = AshOpts.take(opts)

    names = MapSet.new(Rosary.list_library_paintings!(ash_opts), & &1.name)
    subjects = MapSet.new(Rosary.list_painting_assignments!(ash_opts), & &1.subject)

    added =
      for painting <- paintings do
        {painting["name"], seed_painting(painting, names, opts[:dry_run], ash_opts)}
      end

    failed = for {name, {:error, _}} <- added, into: MapSet.new(), do: name

    Enum.map(added, &elem(&1, 1)) ++
      for assignment <- assignments do
        seed_assignment(assignment, subjects, failed, opts[:dry_run], ash_opts)
      end
  end

  defp seed_painting(%{"name" => name, "key" => key} = painting, names, dry_run, ash_opts) do
    with false <- MapSet.member?(names, name),
         {:ok, []} <- missing([key | variant_keys(painting)]),
         {:ok, _painting} <- add_painting(painting, dry_run, ash_opts) do
      {:ok, name}
    else
      true -> {:skipped, name}
      {:ok, missing} -> {:error, "#{name}: not in the bucket: #{Enum.join(missing, ", ")}"}
      {:error, error} -> {:error, "#{name}: #{summary(error)}"}
    end
  end

  defp add_painting(painting, true, _ash_opts), do: {:ok, painting}

  # Both or neither: a row with no picture would be skipped by the next run.
  defp add_painting(painting, _dry_run, ash_opts) do
    credit = for field <- @credit, into: %{}, do: {"image_#{field}", painting[field]}

    Rosary.all_or_nothing(fn ->
      with {:ok, row} <-
             Rosary.create_painting(Map.put(credit, "name", painting["name"]), ash_opts) do
        Rosary.update_painting_artwork(
          row,
          %{
            "image_key" => painting["key"],
            "image_width" => painting["width"],
            "image_height" => painting["height"],
            "image_updated_at" => DateTime.truncate(DateTime.utc_now(), :second),
            "image_variant_widths" => widths(painting)
          },
          ash_opts
        )
      end
    end)
  end

  defp seed_assignment(assignment, subjects, failed, dry_run, ash_opts) do
    %{"subject" => subject, "painting" => painting} = assignment

    cond do
      MapSet.member?(subjects, subject) ->
        {:skipped, subject}

      MapSet.member?(failed, painting) ->
        {:error, "#{subject}: its painting #{painting} was not added"}

      dry_run ->
        {:ok, subject}

      true ->
        assignment
        |> Map.delete("painting")
        |> Map.put("painting_name", painting)
        |> Rosary.assign_painting(ash_opts)
        |> case do
          {:ok, _assignment} -> {:ok, subject}
          {:error, error} -> {:error, "#{subject}: #{summary(error)}"}
        end
    end
  end

  @doc "How many results were `:ok`, `:skipped` and `:error`, and the failures."
  @spec summarize([result]) :: %{
          ok: non_neg_integer,
          skipped: non_neg_integer,
          failures: [String.t()]
        }
  def summarize(results) do
    %{
      ok: Enum.count(results, &match?({:ok, _}, &1)),
      skipped: Enum.count(results, &match?({:skipped, _}, &1)),
      failures: for({:error, message} <- results, do: message)
    }
  end

  defp widths(painting), do: Variants.widths_for(painting["width"])

  defp variant_keys(painting),
    do: Enum.map(widths(painting), &Variants.key(painting["key"], &1))

  # The keys the bucket does not hold, or the error that kept it from saying.
  defp missing(keys) do
    Enum.reduce_while(keys, {:ok, []}, fn key, {:ok, missing} ->
      case S3.audio_exists?(key, bucket: Application.get_env(:lumen_viae, :aws_s3_public_bucket)) do
        {:ok, true} -> {:cont, {:ok, missing}}
        {:ok, false} -> {:cont, {:ok, missing ++ [key]}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp summary(reason) when is_atom(reason) or is_tuple(reason), do: inspect(reason)
  defp summary(error), do: Rosary.error_summary(error)
end
