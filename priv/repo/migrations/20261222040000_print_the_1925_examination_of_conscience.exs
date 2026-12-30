defmodule LumenViae.Repo.Migrations.PrintThe1925ExaminationOfConscience do
  @moduledoc """
  The examination of conscience takes the words of *Blessed Be God* (Callan
  and McHugh, P. J. Kenedy & Sons, New York, 1925, pp. 21 to 24, the
  Commandments' words from pp. xxii and xxiii), word for word (Abraham, 22
  Dec 2026: "Blessed Be God, 1925, word for word"). The words it had named
  no source. `priv/library/prayer_book.json` holds the same text; this
  changes the book already in the database.

  Only a row still holding the old words is changed, so an edit made in the
  console since is never written over, and `down` puts the old words back
  the same way. The book's edition moves with it: its date so the apps fetch
  the book again, its version because a running server keeps the book under
  it. Nothing to do where the book is not in the database.
  """
  use Ecto.Migration

  @key "examination_of_conscience"

  @old_origin "After the Ten Commandments"
  @new_origin "Blessed Be God, by Fr Charles J. Callan, O.P. and Fr John A. McHugh, O.P. (New York: P. J. Kenedy & Sons, 1925)"
  @new_short_credit "Blessed Be God · Fr Charles J. Callan and Fr John A. McHugh, 1925"

  @old_english """
  [Ask the Holy Ghost for light, then go slowly; pause where a question touches you.]

  [I. I am the Lord thy God; thou shalt not have strange gods before Me.]
  Have I neglected my daily prayers, or said them without attention?
  Have I doubted or denied a truth of the faith, or put my faith in danger by what I read or the company I keep?
  Have I sought help from fortune-tellers, horoscopes, charms or the occult?
  Have I despaired of God's mercy, or presumed upon it in order to sin?
  Have I received a sacrament unworthily, or treated holy things with irreverence?

  [II. Thou shalt not take the name of the Lord thy God in vain.]
  Have I used the name of God, of Jesus, or of the Saints carelessly or in anger?
  Have I cursed, or spoken with contempt of God, of the Church, or of holy things?
  Have I sworn an oath falsely, or without need?
  Have I broken a vow or a promise made to God?

  [III. Remember thou keep holy the Sabbath day.]
  Have I missed Mass on a Sunday or holyday of obligation through my own fault?
  Have I come late or left early without good reason, or been wilfully distracted at Mass?
  Have I done unnecessary servile work on Sunday, or kept others from keeping it holy?

  [IV. Honour thy father and thy mother.]
  Have I been disrespectful or disobedient to my parents, or neglected them in their need?
  Have I failed to teach my children the faith, or to give them a good example?
  Have I failed in my duties to my husband or wife, or to those in my care?
  Have I disobeyed lawful authority, or neglected my duties as a citizen?

  [V. Thou shalt not kill.]
  Have I nursed anger, hatred or a desire for revenge, or refused to forgive?
  Have I injured anyone in body, or had any part in an abortion?
  Have I harmed my own life or health by excess in drink or drugs, or by recklessness?
  Have I led another into sin by my words or my example?

  [VI. Thou shalt not commit adultery.]
  Have I committed impure acts, alone or with another?
  Have I looked at, read or watched what is impure?
  Have I been unfaithful to my husband or wife, or frustrated the purpose of marriage?
  Have I put myself needlessly in the occasion of impurity?

  [VII. Thou shalt not steal.]
  Have I stolen, or kept what belongs to another?
  Have I cheated anyone, or damaged another's property?
  Have I failed to pay my debts, or to give honest work for my wage?
  Have I neglected to make restitution where I owe it?
  Have I refused help to the poor when I was able to give it?

  [VIII. Thou shalt not bear false witness against thy neighbour.]
  Have I lied?
  Have I made known another's faults without need?
  Have I harmed anyone's good name by saying what is untrue?
  Have I judged others rashly, or betrayed a secret entrusted to me?

  [IX. Thou shalt not covet thy neighbour's wife.]
  Have I consented to impure thoughts or desires, or taken pleasure in them?
  Have I desired another's husband or wife?
  Have I been careless in guarding my eyes and my imagination?

  [X. Thou shalt not covet thy neighbour's goods.]
  Have I envied what others have?
  Have I desired to have unjustly what belongs to another?
  Have I set my heart on money and possessions more than on God?

  [The Precepts of the Church]
  Have I kept the days of fasting and abstinence?
  Have I confessed at least once a year, and received Holy Communion in the Easter time?
  Have I helped to support the Church according to my means?
  Have I kept the laws of the Church concerning marriage?

  [The Seven Capital Sins]
  Pride: have I thought too well of myself, or looked down on others?
  Covetousness: have I loved money and things too much?
  Lust: have I given way to impurity in thought, word or deed?
  Anger: have I lost my temper, or kept up resentment?
  Gluttony: have I eaten or drunk to excess?
  Envy: have I been saddened by another's good?
  Sloth: have I been idle in my duties, or in the service of God?

  [Then make an act of contrition, and resolve by God's grace to sin no more.]
  """

  @new_english """
  It is necessary that we tell in confession, as far as we can remember, all the mortal or grievous sins we may have been guilty of since our last worthy confession, giving the number of times each one has been committed. If we have nothing but venial or light sins to tell, it is always well to include one or other of the more serious sins of the past. The following list will help us to know our sins.

  [Preliminary Examination]
  When did you make your last confession?
  Did you have real sorrow for the sins then told?
  Did you conceal or forget any mortal sin?
  Have you performed your penance, and done as your confessor directed?
  Have you really tried to keep your good resolutions?

  [First Commandment. Thou shalt not have strange gods before me.]
  Have you doubted in matters of faith?
  consulted fortune-tellers?
  believed in dreams?
  made use of superstitious practices?
  gone to places of false worship?
  belonged to forbidden societies?
  read anti-Catholic books and papers?
  neglected your religious instruction?
  omitted religious duties through human respect?
  Have you murmured against God, or despaired of His mercy?
  Or have you rashly presumed on His goodness in committing sin?
  Have you neglected your daily prayers?
  been irreverent toward God, sacred persons, places, or things?

  [Second Commandment. Thou shalt not take the name of the Lord thy God in vain.]
  Have you taken the name of God in vain?
  spoken disrespectfully of the saints or holy things?
  sworn falsely, rashly, or in slight and trivial matters?
  Have you cursed, blasphemed, or caused others to do so?

  [Third Commandment. Remember that thou keep holy the Sabbath-day.]
  Have you kept holy the Sunday and holydays by assisting at Mass with devotion?
  Have you performed or commanded unnecessary servile work?
  bought or sold without necessity, or in any other way profaned these days?

  [Fourth Commandment. Honor thy father and thy mother.]
  Have you shown due honor and obedience to your parents, pastors, and other superiors?
  Have you been respectful to aged persons?
  Have you had proper care for your children and those dependent upon you, in particular as regards religious training and duties?
  Have you given them good example?

  [Fifth Commandment. Thou shalt not kill.]
  Have you procured, desired, or hastened the death of any one?
  Have you been guilty of anger, hatred, quarreling, revenge?
  used provoking language, insulting words, ridicule?
  refused to speak to others?
  caused enmities?
  given scandal?

  [Sixth and Ninth Commandments. Thou shalt not commit adultery. Thou shalt not covet thy neighbor's wife.]
  Have you been guilty of impurity or immodesty in thoughts, words, or actions?
  Have you put yourself in an occasion of sin by reading bad books, keeping bad company, attending immoral performances, and the like?
  Have you been an occasion of sin to others by your conversation, dress, actions?

  [Seventh and Tenth Commandments. Thou shalt not steal. Thou shalt not covet thy neighbor's house.]
  Have you stolen or retained ill-gotten goods?
  cheated?
  refused to pay your just debts?
  damaged or wasted the property of others?
  accepted bribes?
  neglected to make restitution, or to help the poor?
  Have you coveted what belongs to others?

  [Eighth Commandment. Thou shalt not bear false witness against thy neighbor.]
  Have you borne false witness for or against another?
  been guilty of detraction, flattery, hypocrisy, lying, rash judgment?

  [Precepts of the Church]
  Have you observed the Sundays and holydays by hearing Mass and avoiding servile works?
  Have you neglected prescribed fasts and abstinences without sufficient reason?
  Have you confessed your mortal sins at least once a year?
  Have you gone to Holy Communion during the Easter time?
  Have you contributed according to your means to religion and the Church?
  Have you married not in accordance with the laws of the Catholic Church, or aided others in doing so?

  [Capital Sins]
  Have you been guilty of pride, vainglory, love of applause, contempt of others?
  Have you been too eager in seeking the goods of this world, or had your heart set on them?
  Have you violated the Sixth and Ninth Commandments in any way?
  Have you been guilty of unreasonable anger, or disagreeableness of disposition?
  Have you eaten or drunk to excess, or caused others to do so?
  Have you rejoiced at the misfortune, or been grieved at the success of others?
  Have you wasted time in idleness and self-indulgence?
  Have you neglected the duties of your state of life, or performed them remissly?
  Have you desired to commit sin, or gloried in sin committed?
  """

  def up do
    """
    UPDATE book_prayers
    SET english = $2, origin = $3, origin_credit = true, short_credit = $4,
        updated_at = date_trunc('second', now() AT TIME ZONE 'utc')
    WHERE key = $1 AND english = $5
    """
    |> repo().query!([
      @key,
      String.trim(@new_english),
      @new_origin,
      @new_short_credit,
      String.trim(@old_english)
    ])
    |> revise("examination-1925-20261222")
  end

  def down do
    """
    UPDATE book_prayers
    SET english = $2, origin = $3, origin_credit = false, short_credit = NULL,
        updated_at = date_trunc('second', now() AT TIME ZONE 'utc')
    WHERE key = $1 AND english = $4
    """
    |> repo().query!([@key, String.trim(@old_english), @old_origin, String.trim(@new_english)])
    |> revise("examination-back-20261222")
  end

  defp revise(%{num_rows: 0}, _version), do: :ok

  defp revise(_changed, version) do
    repo().query!(
      """
      UPDATE library_editions
      SET version = $1,
          updated_at = GREATEST(date_trunc('second', now() AT TIME ZONE 'utc'), updated_at + interval '1 second')
      WHERE document = 'prayer_book'
      """,
      [version]
    )
  end
end
