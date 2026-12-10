import QRCode from "qrcode";
import type { MatchQRData } from "../types";

/**
 * Generate QR code data URL for match details
 * @param data - Match QR data containing league, match, and team identifiers
 * @returns Data URL string that can be used in img src attribute
 * @throws Error if QR code generation fails
 */
export async function generateMatchQRCode(data: MatchQRData): Promise<string> {
  const jsonString = JSON.stringify(data);

  return await QRCode.toDataURL(jsonString, {
    width: 200,
    margin: 2,
    errorCorrectionLevel: "M",
  });
}
