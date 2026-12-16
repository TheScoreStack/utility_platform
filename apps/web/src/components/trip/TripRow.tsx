import { Link } from "react-router-dom";
import { formatTripRange } from "../../lib/tripFormat";
import { calendarParts, formatMoney, tripTone, type TripWithStatus } from "../../lib/tripStatus";

export const CalendarTile = ({ iso }: { iso?: string | null }) => {
  const parts = calendarParts(iso);
  return (
    <span className="cal-tile" aria-hidden="true">
      {parts ? (
        <>
          <span className="cal-tile__month">{parts.month}</span>
          <span className="cal-tile__day">{parts.day}</span>
        </>
      ) : (
        <svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" strokeWidth={1.8} strokeLinecap="round" strokeLinejoin="round">
          <path d="M7 3h10v18l-2.5-1.5L12 21l-2.5-1.5L7 21zM10 8h4M10 12h4" />
        </svg>
      )}
    </span>
  );
};

/** One trip: when it is, and what you owe or are owed on it. */
export const TripRow = ({ trip, archived = false }: { trip: TripWithStatus; archived?: boolean }) => {
  const tone = archived ? "neutral" : tripTone(trip);
  const amount =
    tone === "owe"
      ? formatMoney(trip.outstandingBalance ?? 0, trip.currency)
      : tone === "owed"
        ? formatMoney(trip.owedToYou ?? 0, trip.currency)
        : null;
  return (
    <li>
      <Link to={`/group-expenses/trips/${trip.tripId}`} className="group-row group-row--link">
        <CalendarTile iso={trip.startDate} />
        <span className="group-row__body">
          <span className="group-row__text">
            <span className="group-row__title">{trip.name}</span>
            <span className="group-row__sub">
              {trip.startDate || trip.endDate ? formatTripRange(trip.startDate, trip.endDate) : "No dates"}
              {trip.hasPendingActions ? ", needs confirming" : ""}
            </span>
          </span>
          {amount && (
            <span className={`trip-row__status ${tone === "owe" ? "is-owe" : "is-owed"}`}>
              <span className="money">{amount}</span>
              <span className="trip-row__status-label">{tone === "owe" ? "you owe" : "owed to you"}</span>
            </span>
          )}
        </span>
      </Link>
    </li>
  );
};
