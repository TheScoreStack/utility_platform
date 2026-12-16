import { useMemo } from "react";
import { Link } from "react-router-dom";
import { useQuery } from "@tanstack/react-query";
import type { ModuleDefinition } from "../modules/registry";
import { api } from "../lib/api";
import type { TripListResponse } from "../types";
import { formatTripRange } from "../lib/tripFormat";
import { calendarParts, formatMoney, tripTone, type TripWithStatus } from "../lib/tripStatus";
import { CalendarTile } from "../components/trip/TripRow";

interface ModuleHubProps {
  modules: ModuleDefinition[];
}

const DAY_MS = 24 * 60 * 60 * 1000;

const inDays = (date: Date) => {
  const today = new Date();
  today.setHours(0, 0, 0, 0);
  const days = Math.round((date.getTime() - today.getTime()) / DAY_MS);
  if (days <= 0) return "Today";
  if (days === 1) return "Tomorrow";
  if (days < 14) return `In ${days} days`;
  if (days < 60) return `In ${Math.round(days / 7)} weeks`;
  return `In ${Math.round(days / 30)} months`;
};

/** Home: what you owe or are owed, what's coming up, then the tools. */
const ModuleHub = ({ modules }: ModuleHubProps) => {
  const hasTrips = modules.some((module) => module.id === "group-expenses");
  const { data } = useQuery({
    queryKey: ["trips"],
    queryFn: () => api.get<TripListResponse>("/trips"),
    enabled: hasTrips
  });

  const trips = useMemo(
    () => ((data?.trips ?? []) as TripWithStatus[]).filter((trip) => !trip.archivedAt),
    [data]
  );

  const balances = useMemo(
    () =>
      trips
        .filter((trip) => tripTone(trip) !== "neutral")
        .map((trip) => {
          const owe = tripTone(trip) === "owe";
          return {
            trip,
            owe,
            amount: owe ? trip.outstandingBalance ?? 0 : trip.owedToYou ?? 0
          };
        })
        .sort((a, b) => b.amount - a.amount),
    [trips]
  );

  const upcoming = useMemo(() => {
    const today = new Date();
    today.setHours(0, 0, 0, 0);
    return trips
      .map((trip) => ({ trip, start: calendarParts(trip.startDate)?.date }))
      .filter((row): row is { trip: TripWithStatus; start: Date } =>
        Boolean(row.start && row.start.getTime() >= today.getTime())
      )
      .sort((a, b) => a.start.getTime() - b.start.getTime())
      .slice(0, 2);
  }, [trips]);

  const tools = modules.filter((module) => !module.restricted);
  const work = modules.filter((module) => module.restricted);

  return (
    <div className="page home">
      <h1 className="large-title">Home</h1>

      {modules.length === 0 && (
        <p className="plain-section__note">You don’t have access to any tools yet.</p>
      )}

      {balances.length > 0 && (
        <section className="plain-section" aria-labelledby="home-balances">
          <h2 className="section-title-lg" id="home-balances">Balances</h2>
          <ul className="group">
            {balances.map(({ trip, owe, amount }) => (
              <li key={trip.tripId}>
                <Link to={`/group-expenses/trips/${trip.tripId}`} className="group-row group-row--link">
                  <span className={`money-tile ${owe ? "money-tile--owe" : "money-tile--owed"}`} aria-hidden="true">
                    <svg viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" strokeWidth={2.2} strokeLinecap="round" strokeLinejoin="round">
                      <path d={owe ? "M7 17L17 7M9 7h8v8" : "M17 7L7 17M15 17H7V9"} />
                    </svg>
                  </span>
                  <span className="group-row__body">
                    <span className="group-row__text">
                      <span className="group-row__title">{owe ? "You owe" : "You’re owed"}</span>
                      <span className="group-row__sub">{trip.name}</span>
                    </span>
                    <span className={`home-amount money ${owe ? "is-owe" : "is-owed"}`}>
                      {formatMoney(amount, trip.currency)}
                    </span>
                  </span>
                </Link>
              </li>
            ))}
          </ul>
        </section>
      )}

      {upcoming.length > 0 && (
        <section className="plain-section" aria-labelledby="home-upcoming">
          <h2 className="section-title-lg" id="home-upcoming">Coming up</h2>
          <ul className="group">
            {upcoming.map(({ trip, start }) => (
              <li key={trip.tripId}>
                <Link to={`/group-expenses/trips/${trip.tripId}`} className="group-row group-row--link">
                  <CalendarTile iso={trip.startDate} />
                  <span className="group-row__body">
                    <span className="group-row__text">
                      <span className="group-row__title">{trip.name}</span>
                      <span className="group-row__sub">
                        {inDays(start)}, {formatTripRange(trip.startDate, trip.endDate)}
                      </span>
                    </span>
                  </span>
                </Link>
              </li>
            ))}
          </ul>
        </section>
      )}

      {tools.length > 0 && (
        <section className="plain-section" aria-labelledby="home-tools">
          <h2 className="section-title-lg" id="home-tools">Tools</h2>
          <div className="tool-grid">
            {tools.map((module) => (
              <Link key={module.id} to={module.path} className="tool-card">
                <span className="tool-card__icon">{module.icon}</span>
                <span className="tool-card__name">{module.shortName}</span>
              </Link>
            ))}
          </div>
        </section>
      )}

      {work.length > 0 && (
        <section className="plain-section" aria-labelledby="home-work">
          <h2 className="section-title-lg" id="home-work">Work</h2>
          <div className="tool-grid tool-grid--wide">
            {work.map((module) => (
              <Link key={module.id} to={module.path} className="tool-card tool-card--row">
                <span className="tool-card__icon">{module.icon}</span>
                <span className="tool-card__name">{module.shortName}</span>
              </Link>
            ))}
          </div>
        </section>
      )}
    </div>
  );
};

export default ModuleHub;
