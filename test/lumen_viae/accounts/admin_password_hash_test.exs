defmodule LumenViae.Accounts.AdminPasswordHashTest do
  @moduledoc """
  The password hash is AshAuthentication's alone: an admin reading admins,
  as AshAdmin's data browser does, does not get it, while signing in
  (which needs it) still works.
  """
  use LumenViae.DataCase, async: true

  alias LumenViae.Accounts
  alias LumenViae.Accounts.Admin
  alias LumenViae.Test.Admins

  test "an admin reading an admin sees the email but not the password hash" do
    stored = Admins.admin_fixture()

    {:ok, read} =
      Accounts.get_admin_by_email(to_string(stored.email), actor: Admins.admin())

    assert read.id == stored.id
    assert to_string(read.email) == to_string(stored.email)
    assert %Ash.NotLoaded{} = read.hashed_password
  end

  test "signing in still reads the hash" do
    stored = Admins.admin_fixture()
    strategy = AshAuthentication.Info.strategy!(Admin, :password)

    assert {:ok, %Admin{}} =
             AshAuthentication.Strategy.action(strategy, :sign_in, %{
               email: to_string(stored.email),
               password: Admins.password()
             })

    assert {:error, _wrong} =
             AshAuthentication.Strategy.action(strategy, :sign_in, %{
               email: to_string(stored.email),
               password: "not the password"
             })
  end

  describe "the hash as a filter, a sort or a calculation" do
    require Ash.Expr
    require Ash.Query

    alias Ash.Error.Query.InvalidFilterReference
    alias Ash.Error.Query.NoSuchField
    alias Ash.Error.Query.UnsortableField

    # Which rows match, and in what order, would give the hash away a piece
    # at a time, though no row carries it.
    test "an admin cannot filter admins by the password hash" do
      Admins.admin_fixture()

      for filter <- [
            Ash.Query.filter(Admin, contains(hashed_password, "$2b$")),
            Ash.Query.filter(Admin, hashed_password > "$2b$12$M"),
            Ash.Query.filter(Admin, is_nil(email) or contains(hashed_password, "$2b$"))
          ] do
        assert {:error, %Ash.Error.Invalid{errors: [%InvalidFilterReference{}]}} =
                 Ash.read(filter, actor: Admins.admin())

        assert {:error, %Ash.Error.Invalid{errors: [%InvalidFilterReference{}]}} =
                 Ash.count(filter, actor: Admins.admin())
      end
    end

    test "an admin cannot sort admins by the password hash" do
      Admins.admin_fixture()

      for sorted <- [
            Ash.Query.sort(Admin, hashed_password: :asc),
            Ash.Query.sort(Admin, email: :asc, hashed_password: :desc),
            Ash.Query.distinct(Admin, :hashed_password)
          ] do
        assert {:error, %Ash.Error.Invalid{errors: [%UnsortableField{}]}} =
                 Ash.read(sorted, actor: Admins.admin())
      end
    end

    test "an admin cannot have the hash back as a calculation or by selecting it" do
      Admins.admin_fixture()
      admin = Admins.admin()

      assert {:error, %Ash.Error.Invalid{errors: [%NoSuchField{}]}} =
               Admin
               |> Ash.Query.calculate(:copy, :string, Ash.Expr.expr(hashed_password))
               |> Ash.read(actor: admin)

      # Selected after the preparation ran, when the query was built.
      assert {:ok, [_one | _more] = admins} =
               Admin
               |> Ash.Query.for_read(:read, %{}, actor: admin)
               |> Ash.Query.select([:id, :hashed_password])
               |> Ash.read()

      assert Enum.all?(admins, &match?(%Ash.NotLoaded{}, &1.hashed_password))
    end
  end
end
