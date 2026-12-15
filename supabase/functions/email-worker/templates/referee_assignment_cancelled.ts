import { compose, type TemplateDef } from "./common.ts";

/** A referee assignment was withdrawn (S106). */
export const refereeAssignmentCancelled: TemplateDef = {
  fields: { leagueName: "text", teamA: "text", teamB: "text" },
  render(p, locale) {
    if (locale === "pl") {
      return compose(locale, {
        subject: `Odwołano sędziowanie: ${p.teamA} - ${p.teamB}`,
        paragraphs: [
          `Przydział do sędziowania meczu ${p.teamA} - ${p.teamB} w lidze ${p.leagueName} został odwołany.`,
        ],
      });
    }
    return compose(locale, {
      subject: `Refereeing cancelled: ${p.teamA} - ${p.teamB}`,
      paragraphs: [
        `Your assignment to referee the match ${p.teamA} - ${p.teamB} in league ${p.leagueName} was cancelled.`,
      ],
    });
  },
};
