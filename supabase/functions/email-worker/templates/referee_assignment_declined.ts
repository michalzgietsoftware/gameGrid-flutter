import { baseUrl, compose, formatWarsaw, type TemplateDef } from "./common.ts";

/**
 * The referee declined or withdrew (outcome declined), or did not answer before the start (outcome expired).
 * Sent to the owner or admin who assigned the referee, else to the league owner (S106).
 */
export const refereeAssignmentDeclined: TemplateDef = {
  fields: {
    leagueName: "text",
    season: "text",
    teamA: "text",
    teamB: "text",
    scheduledAt: "timestamp",
    outcome: "outcome",
  },
  render(p, locale, siteUrl) {
    const when = formatWarsaw(p.scheduledAt, locale);
    const url = `${baseUrl(siteUrl)}/dashboard`;
    if (locale === "pl") {
      const text = p.outcome === "expired"
        ? `Sędzia nie odpowiedział przed rozpoczęciem meczu ${p.teamA} - ${p.teamB}, ${when}, w lidze ${p.leagueName} (${p.season}). Przydział wygasł.`
        : `Sędzia odmówił sędziowania meczu ${p.teamA} - ${p.teamB}, ${when}, w lidze ${p.leagueName} (${p.season}).`;
      return compose(locale, {
        subject: p.outcome === "expired"
          ? `Brak odpowiedzi sędziego: ${p.teamA} - ${p.teamB}`
          : `Sędzia odmówił: ${p.teamA} - ${p.teamB}`,
        paragraphs: [text],
        action: { label: "Otwórz panel ligi", url },
      });
    }
    const text = p.outcome === "expired"
      ? `The referee did not answer before the start of the match ${p.teamA} - ${p.teamB}, ${when}, in league ${p.leagueName} (${p.season}). The assignment expired.`
      : `The referee declined the match ${p.teamA} - ${p.teamB}, ${when}, in league ${p.leagueName} (${p.season}).`;
    return compose(locale, {
      subject: p.outcome === "expired"
        ? `No referee answer: ${p.teamA} - ${p.teamB}`
        : `Referee declined: ${p.teamA} - ${p.teamB}`,
      paragraphs: [text],
      action: { label: "Open your leagues", url },
    });
  },
};
