import { baseUrl, compose, type TemplateDef } from "./common.ts";

/** A match result was entered by a referee and waits for the league owner (S106). */
export const resultAwaitingApproval: TemplateDef = {
  fields: { leagueName: "text", teamA: "text", teamB: "text", matchId: "id" },
  render(p, locale, siteUrl) {
    const url = `${baseUrl(siteUrl)}/matches/${p.matchId}`;
    if (locale === "pl") {
      return compose(locale, {
        subject: `Wynik czeka na zatwierdzenie: ${p.teamA} - ${p.teamB}`,
        paragraphs: [
          `Wynik meczu ${p.teamA} - ${p.teamB} w lidze ${p.leagueName} czeka na zatwierdzenie.`,
        ],
        action: { label: "Otwórz mecz", url },
      });
    }
    return compose(locale, {
      subject: `Result awaiting approval: ${p.teamA} - ${p.teamB}`,
      paragraphs: [
        `The result of the match ${p.teamA} - ${p.teamB} in league ${p.leagueName} is waiting for approval.`,
      ],
      action: { label: "Open the match", url },
    });
  },
};
