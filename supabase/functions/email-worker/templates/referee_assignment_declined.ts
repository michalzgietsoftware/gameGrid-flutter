import { compose, type TemplateDef } from "./common.ts";

/** A referee declined an assignment (S106). Sent to the league owner. */
export const refereeAssignmentDeclined: TemplateDef = {
  fields: { leagueName: "text", teamA: "text", teamB: "text" },
  render(p, locale) {
    if (locale === "pl") {
      return compose(locale, {
        subject: `Sędzia odmówił: ${p.teamA} - ${p.teamB}`,
        paragraphs: [
          `Sędzia odmówił sędziowania meczu ${p.teamA} - ${p.teamB} w lidze ${p.leagueName}.`,
        ],
      });
    }
    return compose(locale, {
      subject: `Referee declined: ${p.teamA} - ${p.teamB}`,
      paragraphs: [
        `The referee declined the match ${p.teamA} - ${p.teamB} in league ${p.leagueName}.`,
      ],
    });
  },
};
