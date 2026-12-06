import type { SetScores } from "@/types";

interface ParsedSet {
  home: number | null;
  away: number | null;
}

export interface SetValidationError {
  index: number;
  message: string;
}

export interface MatchValidationResult {
  isValid: boolean;
  setErrors: SetValidationError[];
  formError: string | null;
}

const parseScore = (value: string): number | null => {
  if (value.trim() === "") return null;
  const num = parseInt(value, 10);
  return isNaN(num) ? null : num;
};

/**
 * Validates a single set based on volleyball rules.
 * @param homeNum - The home team's score.
 * @param awayNum - The away team's score.
 * @param isFifthSet - Whether this is the fifth (tie-break) set.
 * @returns An error message string if validation fails, otherwise null.
 */
const validateSingleSet = (homeNum: number, awayNum: number, isFifthSet: boolean): string | null => {
  const winningScore = isFifthSet ? 15 : 25;
  const winner = Math.max(homeNum, awayNum);
  const loser = Math.min(homeNum, awayNum);

  if (homeNum === awayNum) {
    return "Scores must be different.";
  }

  // Check if winner reached the minimum winning score
  if (winner < winningScore) {
    return `Winner must score at least ${winningScore} points.`;
  }

  // Check for the 2-point lead
  if (winner - loser < 2) {
    return `Winner must have at least a 2-point lead.`;
  }

  // If score is above the minimum winning score, it must be a deuce situation
  // where the difference is exactly 2.
  if (winner > winningScore) {
    if (winner - loser !== 2) {
      return `When the winning score is above ${winningScore - 1}, the point difference must be exactly 2.`;
    }
  }

  return null;
};

/**
 * Validates the entire match, including all sets and overall score logic.
 * @param sets - An array of set score strings.
 * @returns A validation result object with isValid flag and error details.
 */
export const validateMatchScores = (sets: { home: string; away: string }[]): MatchValidationResult => {
  const setErrors: SetValidationError[] = [];
  let formError: string | null = null;

  const parsedSets: ParsedSet[] = sets.map((set) => ({
    home: parseScore(set.home),
    away: parseScore(set.away),
  }));

  let homeWins = 0;
  let awayWins = 0;
  let matchFinished = false;
  let filledSetsCount = 0;
  let firstEmptySetIndex = -1;

  for (let index = 0; index < parsedSets.length; index++) {
    const set = parsedSets[index];
    const { home, away } = set;
    const isSetPlayed = home !== null || away !== null;

    if (isSetPlayed) {
      // Check for non-sequential sets
      if (firstEmptySetIndex !== -1) {
        setErrors.push({ index, message: "Sets must be filled sequentially without gaps." });
        // Continue to check other sets but this match is already invalid
      }

      filledSetsCount++;

      if (matchFinished) {
        setErrors.push({ index, message: "No score should be entered after the match is finished." });
        continue; // Skip further validation for this set
      }

      if (home === null || away === null) {
        setErrors.push({ index, message: "Both scores must be filled." });
        continue; // Can't validate further
      }

      const isFifthSet = index === 4;
      const error = validateSingleSet(home, away, isFifthSet);
      if (error) {
        setErrors.push({ index, message: error });
      }

      if (home > away) homeWins++;
      else if (away > home) awayWins++;

      if (homeWins === 3 || awayWins === 3) {
        matchFinished = true;
      }
    } else {
      // This is the first empty set encountered
      if (firstEmptySetIndex === -1) {
        firstEmptySetIndex = index;
      }
    }
  }

  // Now, perform form-level validation after checking all sets
  if (setErrors.length === 0) {
    if (filledSetsCount < 3) {
      formError = "At least 3 sets must be filled.";
    } else if (filledSetsCount > 0 && !matchFinished) {
      formError = "The match is not finished yet. One team must win 3 sets.";
    } else if (homeWins > 3 || awayWins > 3) {
      // This is a safeguard, should be caught by the `matchFinished` logic
      formError = "A team cannot win more than 3 sets.";
    } else if (matchFinished && homeWins + awayWins !== filledSetsCount) {
      formError = "The number of sets won does not match the number of sets played.";
    }
  }

  return {
    isValid: setErrors.length === 0 && formError === null,
    setErrors,
    formError,
  };
};

/**
 * Converts validated set score strings to a SetScores object for submission.
 */
export const buildSetScoresFromState = (sets: { home: string; away: string }[]): SetScores => {
  const filledSets = sets
    .map((set) => ({
      home: parseScore(set.home),
      away: parseScore(set.away),
    }))
    .filter((s) => s.home !== null && s.away !== null);

  return {
    sets: filledSets.map((set) => ({
      // eslint-disable-next-line @typescript-eslint/no-non-null-assertion
      home: set.home!,
      // eslint-disable-next-line @typescript-eslint/no-non-null-assertion
      away: set.away!,
    })),
  };
};
