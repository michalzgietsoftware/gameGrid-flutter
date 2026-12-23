import { baseUrl, compose, formatWarsaw, type TemplateDef } from "./common.ts";

/** A referee is asked to take a match. Sent when the owner or admin assigns the referee (S106). */
export const refereeAssignmentRequested: TemplateDef = {
  fields: {
    leagueName: "text",
    season: "text",
    teamA: "text",
    teamB: "text",
    scheduledAt: "timestamp",
  },
  render(p, locale, siteUrl) {
    const url = `${baseUrl(siteUrl)}/referee-assignments`;
    const when = formatWarsaw(p.scheduledAt, locale);
    if (locale === "pl") {
      return compose(locale, {
        subject: `Prośba o sędziowanie: ${p.teamA} - ${p.teamB}`,
        paragraphs: [
          `Liga ${p.leagueName} (${p.season}) prosi o sędziowanie meczu ${p.teamA} - ${p.teamB}, ${when}.`,
          "Potwierdź lub odmów w zakładce Moje sędziowanie.",
        ],
        action: { label: "Moje sędziowanie", url },
      });
    }
    return compose(locale, {
      subject: `Referee request: ${p.teamA} - ${p.teamB}`,
      paragraphs: [
        `League ${p.leagueName} (${p.season}) asks you to referee the match ${p.teamA} - ${p.teamB}, ${when}.`,
        "Confirm or decline under My refereeing.",
      ],
      action: { label: "My refereeing", url },
    });
  },
};
