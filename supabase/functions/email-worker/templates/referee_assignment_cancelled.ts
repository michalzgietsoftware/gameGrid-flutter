import { baseUrl, compose, formatWarsaw, type TemplateDef } from "./common.ts";

/** A referee assignment was withdrawn by the owner or admin (S106). Sent to the referee. */
export const refereeAssignmentCancelled: TemplateDef = {
  fields: {
    leagueName: "text",
    season: "text",
    teamA: "text",
    teamB: "text",
    scheduledAt: "timestamp",
  },
  render(p, locale, siteUrl) {
    const when = formatWarsaw(p.scheduledAt, locale);
    if (locale === "pl") {
      return compose(locale, {
        subject: `Odwołano sędziowanie: ${p.teamA} - ${p.teamB}`,
        paragraphs: [
          `Przydział do sędziowania meczu ${p.teamA} - ${p.teamB}, ${when}, w lidze ${p.leagueName} (${p.season}) został odwołany.`,
        ],
        action: { label: "Moje sędziowanie", url: `${baseUrl(siteUrl)}/referee-assignments` },
      });
    }
    return compose(locale, {
      subject: `Refereeing cancelled: ${p.teamA} - ${p.teamB}`,
      paragraphs: [
        `Your assignment to referee the match ${p.teamA} - ${p.teamB}, ${when}, in league ${p.leagueName} (${p.season}) was cancelled.`,
      ],
      action: { label: "My refereeing", url: `${baseUrl(siteUrl)}/referee-assignments` },
    });
  },
};
