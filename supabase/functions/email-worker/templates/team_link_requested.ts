import { baseUrl, compose, type TemplateDef } from "./common.ts";

/** A team is asked to be linked to a league (S98). Sent to the league owner. */
export const teamLinkRequested: TemplateDef = {
  fields: { teamName: "text", leagueName: "text", leagueId: "id" },
  render(p, locale, siteUrl) {
    const url = `${baseUrl(siteUrl)}/leagues/${p.leagueId}`;
    if (locale === "pl") {
      return compose(locale, {
        subject: `Prośba o połączenie drużyny: ${p.teamName}`,
        paragraphs: [
          `Drużyna ${p.teamName} prosi o dołączenie do ligi ${p.leagueName}.`,
          "Otwórz ligę, aby zaakceptować lub odrzucić prośbę.",
        ],
        action: { label: "Otwórz ligę", url },
      });
    }
    return compose(locale, {
      subject: `Team link request: ${p.teamName}`,
      paragraphs: [
        `The team ${p.teamName} asks to join league ${p.leagueName}.`,
        "Open the league to accept or decline the request.",
      ],
      action: { label: "Open the league", url },
    });
  },
};
