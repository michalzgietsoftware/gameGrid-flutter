import { baseUrl, compose, type TemplateDef } from "./common.ts";

/** A referee is asked to take a match (VolleyRef, S106). */
export const refereeAssignmentRequested: TemplateDef = {
  fields: { leagueName: "text", teamA: "text", teamB: "text", matchId: "id" },
  render(p, locale, siteUrl) {
    const url = `${baseUrl(siteUrl)}/matches/${p.matchId}`;
    if (locale === "pl") {
      return compose(locale, {
        subject: `Prośba o sędziowanie: ${p.teamA} - ${p.teamB}`,
        paragraphs: [
          `Liga ${p.leagueName} prosi o sędziowanie meczu ${p.teamA} - ${p.teamB}.`,
          "Otwórz stronę meczu, aby zobaczyć szczegóły.",
        ],
        action: { label: "Otwórz mecz", url },
      });
    }
    return compose(locale, {
      subject: `Referee request: ${p.teamA} - ${p.teamB}`,
      paragraphs: [
        `League ${p.leagueName} asks you to referee the match ${p.teamA} - ${p.teamB}.`,
        "Open the match page for the details.",
      ],
      action: { label: "Open the match", url },
    });
  },
};
