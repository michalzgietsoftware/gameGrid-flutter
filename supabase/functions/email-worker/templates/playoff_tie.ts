import { baseUrl, compose, type TemplateDef } from "./common.ts";

/**
 * The regular season of a league ended with a tie that blocks the playoff (S157). Sent to the owner and every admin,
 * one row per recipient. The recipient decides the order of the tied teams in GameGrid; the bracket is created
 * then. The payload carries the league name (at most 200 characters, set by the database) and the league id.
 * The subject is the same text as the l10n key emailPlayoffTieSubject.
 */
export const playoffTie: TemplateDef = {
  fields: { leagueName: "text", leagueId: "id" },
  render(p, locale, siteUrl) {
    const url = `${baseUrl(siteUrl)}/leagues/${p.leagueId}`;
    if (locale === "pl") {
      return compose(locale, {
        subject: `${p.leagueName}: play-off czeka na Twoją decyzję`,
        paragraphs: [
          `Sezon zasadniczy ligi ${p.leagueName} dobiegł końca, ale kilka drużyn ma równy bilans. Ustal ich kolejność, aby utworzyć play-off.`,
        ],
        action: { label: "Otwórz ligę", url },
      });
    }
    return compose(locale, {
      subject: `${p.leagueName}: the playoff waits for your decision`,
      paragraphs: [
        `The regular season of ${p.leagueName} is over, but some teams are tied. Decide their order to create the playoff.`,
      ],
      action: { label: "Open the league", url },
    });
  },
};
