export const formatDate = (isoString: string) => {
  const date = new Date(isoString);
  if (Number.isNaN(date.getTime())) {
    return "Unknown date";
  }

  try {
    return new Intl.DateTimeFormat(undefined, {
      dateStyle: "medium",
      timeStyle: "short"
    }).format(date);
  } catch {
    return date.toLocaleString();
  }
};

export const formatTime = (isoString: string): string => {
  const date = new Date(isoString);
  if (Number.isNaN(date.getTime())) return "";
  try {
    return new Intl.DateTimeFormat(undefined, {
      hour: "numeric",
      minute: "2-digit"
    }).format(date);
  } catch {
    return date.toLocaleTimeString();
  }
};

export const localDayKey = (isoString: string): string => {
  const date = new Date(isoString);
  if (Number.isNaN(date.getTime())) return "unknown";
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, "0");
  const d = String(date.getDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
};

export const formatDayLabel = (isoString: string): { primary: string; secondary?: string } => {
  const date = new Date(isoString);
  if (Number.isNaN(date.getTime())) return { primary: "Unknown date" };
  const today = new Date();
  const todayKey = localDayKey(today.toISOString());
  const yesterday = new Date(today);
  yesterday.setDate(today.getDate() - 1);
  const yesterdayKey = localDayKey(yesterday.toISOString());
  const dayKey = localDayKey(isoString);

  const dateLabel = (() => {
    if (dayKey === todayKey) return "Today";
    if (dayKey === yesterdayKey) return "Yesterday";
    try {
      const includeYear = date.getFullYear() !== today.getFullYear();
      return new Intl.DateTimeFormat(undefined, {
        weekday: "long",
        month: "long",
        day: "numeric",
        ...(includeYear ? { year: "numeric" } : {})
      }).format(date);
    } catch {
      return date.toDateString();
    }
  })();

  let secondary: string | undefined;
  try {
    secondary = new Intl.DateTimeFormat(undefined, {
      month: "short",
      day: "numeric"
    }).format(date);
    if (dayKey === todayKey || dayKey === yesterdayKey) {
      // For Today/Yesterday, secondary already adds value (the actual date)
    } else {
      // For full date labels the secondary would be redundant
      secondary = undefined;
    }
  } catch {
    secondary = undefined;
  }

  return { primary: dateLabel, secondary };
};


/** Parse date-only strings ("2025-09-26") as local midnight, not UTC —
 *  otherwise they render a day early in western timezones. */
const parseLocalDay = (iso: string) =>
  new Date(/^\d{4}-\d{2}-\d{2}$/.test(iso) ? `${iso}T00:00:00` : iso);


/** "Nov 20 – 23", "Nov 28 – Dec 2", "Jan 15 – 19, 2027" — the trip's dates. */
export const formatTripRange = (
  startDate?: string | null,
  endDate?: string | null
): string => {
  if (!startDate && !endDate) return "No dates";
  const start = parseLocalDay(startDate ?? endDate!);
  const end = parseLocalDay(endDate ?? startDate!);
  if (Number.isNaN(start.getTime()) || Number.isNaN(end.getTime())) {
    return [startDate, endDate].filter(Boolean).join(" – ");
  }
  const thisYear = new Date().getFullYear();
  const fmt = new Intl.DateTimeFormat(undefined, {
    month: "short",
    day: "numeric",
    year:
      start.getFullYear() !== thisYear || end.getFullYear() !== thisYear
        ? "numeric"
        : undefined
  });
  try {
    return start.getTime() === end.getTime()
      ? fmt.format(start)
      : (fmt as Intl.DateTimeFormat & {
          formatRange: (a: Date, b: Date) => string;
        }).formatRange(start, end);
  } catch {
    return `${fmt.format(start)} – ${fmt.format(end)}`;
  }
};

type TripDates = {
  startDate?: string | null;
  endDate?: string | null;
  createdAt?: string | null;
};

/** When a trip "happened", for ordering: its own start date when it has one,
 *  otherwise when the tab was opened. */
const tripTime = (trip: TripDates): number => {
  const iso = trip.startDate ?? trip.endDate ?? trip.createdAt;
  if (!iso) return 0;
  const d = parseLocalDay(iso);
  return Number.isNaN(d.getTime()) ? 0 : d.getTime();
};

/** Newest trip first, so the tab you're most likely to want is at the top. */
export const compareTripsNewestFirst = (a: TripDates, b: TripDates): number =>
  tripTime(b) - tripTime(a) ||
  (b.createdAt ?? "").localeCompare(a.createdAt ?? "");
