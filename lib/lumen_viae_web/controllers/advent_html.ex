defmodule LumenViaeWeb.AdventHTML do
  @moduledoc """
  The page at `/advent`: a Carmelite nun's Advent devotion, the Spiritual
  Crib, one practice and one prayer for each day from 1 to 24 December.

  Shared privately, so it stays out of search, the sitemap and the menu. A
  password screen sits in front of it; the password lives in the page, so
  it is a soft gate, not access control.

  The text is hers, word for word. Add nothing to it: no headings, no
  subtitles, no explanations. The only words that are not hers are the
  controls' labels and the line at the foot.
  """
  use LumenViaeWeb, :html

  embed_templates "advent_html/*"

  @days [
    %{
      day: 1,
      title: "The Stable",
      practice:
        "Frequently offer your heart to the Infant Jesus during the day. Ask Him to receive it as His home.",
      prayer: "Sweet Jesus, take my heart and make it meek and pure."
    },
    %{
      day: 2,
      title: "The Roof",
      practice:
        "See that the roof of the stable is in good condition. Carefully avoid uncharitable thoughts and words.",
      prayer: "Jesus, teach me to love my neighbor as myself."
    },
    %{
      day: 3,
      title: "Crevices",
      practice:
        "Stop up the crevices in the stable against the cold and wind: guard your senses against temptations.",
      prayer: "Jesus, help me to keep temptation out of my heart."
    },
    %{
      day: 4,
      title: "Cobwebs",
      practice:
        "Clean away the cobwebs from your spiritual crib. Remove from your heart the desire of being praised.",
      prayer: "My Jesus, I want to please You in all I do today."
    },
    %{
      day: 5,
      title: "The Fence",
      practice:
        "Build a fence around the crib of your heart by keeping strict watch over your eyes at prayer.",
      prayer: "Sweet Jesus, I long to see You."
    },
    %{
      day: 6,
      title: "The Manger",
      practice:
        "Fix the warmest corner of your heart for the manger. Abstain from what you like most in food, comfort or amusement.",
      prayer: "Mary, use these sacrifices to prepare my heart for a worthy Christmas Communion."
    },
    %{
      day: 7,
      title: "Hay",
      practice: "Supply the manger with hay by overcoming feelings of pride, anger or envy.",
      prayer: "Jesus, help me to know and correct my faults."
    },
    %{
      day: 8,
      title: "Soft Straw",
      practice:
        "Perform small acts of mortification; for example, bear difficulties without complaining.",
      prayer: "Jesus, You suffered so much for me; let me suffer for love of You."
    },
    %{
      day: 9,
      title: "Swaddling Clothes",
      practice: "Prepare these by striving to pray fervently and thoughtfully.",
      prayer: "Jesus, let me love You more and more."
    },
    %{
      day: 10,
      title: "Blankets",
      practice:
        "Provide the manger of your heart with soft, warm blankets. Avoid harsh and angry words; try to be kind and gentle with everyone.",
      prayer: "Jesus, help me to be meek and humble like You."
    },
    %{
      day: 11,
      title: "Fuel",
      practice:
        "Bring fuel to the crib. Give up your own will and cheerfully come to the help of others.",
      prayer: "Jesus, let me do Your Will in all things."
    },
    %{
      day: 12,
      title: "Water",
      practice: "Provide fresh, clean water by avoiding every untruthful word and deceitful act.",
      prayer: "Dearest Mary, obtain for me true contrition for my sins."
    },
    %{
      day: 13,
      title: "Provisions",
      practice:
        "Supply the crib with provisions. Deprive yourself of your favorite food as an act of loving sacrifice.",
      prayer: "Jesus, be my strength and nourishment."
    },
    %{
      day: 14,
      title: "Light",
      practice:
        "See that the crib has sufficient light. Be neat and orderly in everything that you do.",
      prayer: "Jesus, be the Light and Life of my soul."
    },
    %{
      day: 15,
      title: "Fire",
      practice:
        "Warm the crib with a cozy fire. Be grateful to God for the love He has shown us in becoming Man.",
      prayer: "My Jesus, teach me how to show my gratitude to You."
    },
    %{
      day: 16,
      title: "The Ox",
      practice: "Lead the ox to the crib. Try to help or relieve someone else in their work.",
      prayer: "I want to serve others for Your love, Jesus."
    },
    %{
      day: 17,
      title: "The Donkey",
      practice:
        "Bring the donkey too. Offer the Divine Infant your bodily strength during the day.",
      prayer: "Jesus, accept my service of love."
    },
    %{
      day: 18,
      title: "Gifts",
      practice:
        "Gather presents for Jesus and His Mother. For example, do small acts of charity whenever you can.",
      prayer: "Jesus, come to accept my gifts and take possession of my heart."
    },
    %{
      day: 19,
      title: "Lambs",
      practice: "Bring the lambs to the crib. Try to be patient and do not complain.",
      prayer: "Jesus, make my heart meek and humble like Yours."
    },
    %{
      day: 20,
      title: "The Shepherds",
      practice:
        "Invite the shepherds to come to the crib. Imitate them by seeking Jesus in the simple events of each day.",
      prayer: "Jesus, help me to love You above all things."
    },
    %{
      day: 21,
      title: "The Key",
      practice: "Provide the stable with a key. Exclude every rash judgement from your heart.",
      prayer: "Dear Jesus, close my heart to all that hurts You."
    },
    %{
      day: 22,
      title: "The Angels",
      practice:
        "Invite the Angels to adore Jesus with you. Obey the inspirations of your Guardian Angel.",
      prayer: "Holy Guardian Angel, never let me forget that you are always with me."
    },
    %{
      day: 23,
      title: "St. Joseph",
      practice:
        "Accompany St. Joseph from door to door. Open your heart and beg him to enter with the Blessed Virgin Mary.",
      prayer: "St. Joseph, prepare me for a worthy Christmas Communion."
    },
    %{
      day: 24,
      title: "The Blessed Virgin",
      practice:
        "Bring Our Lady to the crib you have prepared, so she can lay the Divine Infant in it. Spend the day in loving conversation with Jesus and Mary.",
      prayer: "Come, my Jesus, come: my heart is longing for You."
    }
  ]

  @doc "The 24 days, in order, exactly as she wrote them."
  def days, do: @days
end
