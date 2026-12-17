import { baseUrl, compose, type TemplateDef } from "./common.ts";

/**
 * A league asks to add a team that has a manager (S94). Sent to every manager of the team profile, one row per
 * manager. The manager confirms in GameGrid that the team takes part in the league. The payload carries text only
 * (no ids): the league name, its season and the team name, each at most 200 characters (set by the RPC).
 */
export const teamLinkRequested: TemplateDef = {
  fields: { leagueName: "text", season: "text", teamName: "text" },
  render(p, locale, siteUrl) {
    const url = `${baseUrl(siteUrl)}/teams`;
    if (locale === "pl") {
      return compose(locale, {
        subject: `Prośba o połączenie drużyny: ${p.teamName}`,
        paragraphs: [
          `${p.leagueName} (${p.season}) chce dodać ${p.teamName}. Potwierdź w GameGrid, że Twoja drużyna bierze udział.`,
        ],
        action: { label: "Otwórz swoje drużyny", url },
      });
    }
    return compose(locale, {
      subject: `Team link request: ${p.teamName}`,
      paragraphs: [
        `${p.leagueName} (${p.season}) wants to add ${p.teamName}. Confirm in GameGrid that your team takes part.`,
      ],
      action: { label: "Open your teams", url },
    });
  },
};
