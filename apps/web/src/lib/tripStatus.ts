import type { Trip } from "../types";

/** The trips list carries your position on each trip alongside the trip. */
export type TripWithStatus = Trip & {
  outstandingBalance?: number;
  owedToYou?: number;
  hasPendingActions?: boolean;
};

export const tripTone = (trip: TripWithStatus): "owe" | "owed" | "neutral" => {
  if ((trip.outstandingBalance ?? 0) > 0.005) return "owe";
  if ((trip.owedToYou ?? 0) > 0.005) return "owed";
  return "neutral";
};

export const formatMoney = (value: number, currency: string) =>
  new Intl.NumberFormat(undefined, {
    style: "currency",
    currency,
    minimumFractionDigits: 2,
    maximumFractionDigits: 2
  }).format(value);

/** Month and day for a calendar tile, read as a local date. */
export const calendarParts = (iso?: string | null) => {
  if (!iso) return null;
  const [y, m, d] = iso.slice(0, 10).split("-").map(Number);
  if (!y || !m || !d) return null;
  const date = new Date(y, m - 1, d);
  return {
    month: date.toLocaleDateString(undefined, { month: "short" }),
    day: String(d),
    date
  };
};
