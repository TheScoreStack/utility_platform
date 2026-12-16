import { FormEvent, useEffect, useMemo, useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Link, useNavigate, useSearchParams } from "react-router-dom";
import { SidePanel } from "../components/trip/SidePanel";
import { ChevronRight } from "../components/icons/ToolIcons";
import { api, ApiError, searchUsers as searchUsersRequest } from "../lib/api";
import type { Trip, TripListResponse, UserProfile } from "../types";
import { getInitials, seedAvatar } from "../lib/avatarPalette";
import { compareTripsNewestFirst, formatTripRange } from "../lib/tripFormat";

interface FormState {
  name: string;
  startDate?: string;
  endDate?: string;
}

const defaultFormState: FormState = {
  name: "",
  startDate: "",
  endDate: ""
};

type TripWithStatus = Trip & {
  outstandingBalance?: number;
  owedToYou?: number;
  hasPendingActions?: boolean;
};

const formatCurrencyValue = (value: number, currency: string) =>
  new Intl.NumberFormat(undefined, {
    style: "currency",
    currency,
    maximumFractionDigits: 2
  }).format(value);


const tripTone = (trip: TripWithStatus): "owe" | "owed" | "neutral" => {
  if ((trip.outstandingBalance ?? 0) > 0) return "owe";
  if ((trip.owedToYou ?? 0) > 0) return "owed";
  return "neutral";
};

const TripListPage = () => {
  const queryClient = useQueryClient();
  const navigate = useNavigate();
  const [form, setForm] = useState<FormState>(defaultFormState);
  const [error, setError] = useState<string | null>(null);
  const [selectedMembers, setSelectedMembers] = useState<UserProfile[]>([]);
  const [searchTerm, setSearchTerm] = useState("");
  const [searchResults, setSearchResults] = useState<UserProfile[]>([]);
  const [searchMessage, setSearchMessage] = useState<string | null>(null);

  const { data, isLoading } = useQuery({
    queryKey: ["trips"],
    queryFn: () => api.get<TripListResponse>("/trips")
  });

  const allTrips = useMemo<TripWithStatus[]>(
    () => (data?.trips ?? []) as TripWithStatus[],
    [data]
  );
  const trips = useMemo(
    () =>
      allTrips
        .filter((trip) => !trip.archivedAt)
        .sort(compareTripsNewestFirst),
    [allTrips]
  );
  const archivedTrips = useMemo(
    () =>
      allTrips
        .filter((trip) => Boolean(trip.archivedAt))
        .sort((a, b) =>
          (b.archivedAt ?? "").localeCompare(a.archivedAt ?? "")
        ),
    [allTrips]
  );
  const [archivedOpen, setArchivedOpen] = useState(false);
  // "+ New trip" in the rail links here with ?new=1.
  const [searchParams, setSearchParams] = useSearchParams();
  const [creating, setCreating] = useState(searchParams.get("new") === "1");
  useEffect(() => {
    if (searchParams.get("new") === "1") {
      setCreating(true);
      setSearchParams({}, { replace: true });
    }
  }, [searchParams, setSearchParams]);
  const closeCreate = () => {
    setCreating(false);
    setError(null);
  };

  const createMutation = useMutation({
    mutationFn: (payload: unknown) => api.post<Trip>("/trips", payload),
    onSuccess: (trip) => {
      queryClient.invalidateQueries({ queryKey: ["trips"] });
      setCreating(false);
      navigate(`/group-expenses/trips/${trip.tripId}`);
      setForm(defaultFormState);
      setSelectedMembers([]);
      setSearchResults([]);
      setSearchTerm("");
    },
    onError: (err: unknown) => {
      if (err instanceof ApiError) {
        setError(err.message);
      } else {
        setError("Failed to create group");
      }
    }
  });

  const searchMutation = useMutation({
    mutationFn: (query: string) => searchUsersRequest(query),
    onSuccess: (response) => {
      setSearchResults(response.users);
      setSearchMessage(
        response.users.length ? null : "No people found with that email prefix"
      );
    },
    onError: (err: unknown) => {
      if (err instanceof ApiError) {
        setSearchMessage(err.message);
      } else {
        setSearchMessage("Unable to search users");
      }
    }
  });

  const runSearch = () => {
    setSearchMessage(null);
    if (!searchTerm.trim()) {
      setSearchMessage("Enter at least one character to search");
      return;
    }
    searchMutation.mutate(searchTerm.trim());
  };

  const handleSubmit = (event: FormEvent) => {
    event.preventDefault();
    setError(null);
    if (!form.name.trim()) {
      setError("Group name is required");
      return;
    }

    createMutation.mutate({
      name: form.name.trim(),
      startDate: form.startDate || undefined,
      endDate: form.endDate || undefined,
      currency: "USD",
      members: selectedMembers.map((member) => ({ userId: member.userId }))
    });
  };

  const addSelectedMember = (profile: UserProfile) => {
    setSelectedMembers((prev) => {
      if (prev.some((member) => member.userId === profile.userId)) {
        return prev;
      }
      return [...prev, profile];
    });
  };

  const removeSelectedMember = (userId: string) => {
    setSelectedMembers((prev) =>
      prev.filter((member) => member.userId !== userId)
    );
  };

  const tripRow = (trip: TripWithStatus, archived = false) => {
    const tone = archived ? "neutral" : tripTone(trip);
    const status =
      tone === "owe" && typeof trip.outstandingBalance === "number"
        ? { text: `You owe ${formatCurrencyValue(trip.outstandingBalance, trip.currency)}`, cls: "trip-row__status--owe" }
        : tone === "owed" && typeof trip.owedToYou === "number"
          ? { text: `Owed ${formatCurrencyValue(trip.owedToYou, trip.currency)}`, cls: "trip-row__status--owed" }
          : null;
    return (
      <li key={trip.tripId}>
        <Link
          to={`/group-expenses/trips/${trip.tripId}`}
          className="group-row group-row--link"
        >
          <span className="group-row__text">
            <span className="group-row__title">{trip.name}</span>
            <span className="group-row__sub">
              {formatTripRange(trip.startDate, trip.endDate)}
              {trip.hasPendingActions ? " · needs confirming" : ""}
            </span>
          </span>
          {status && (
            <span className={`trip-row__status ${status.cls}`}>{status.text}</span>
          )}
          <ChevronRight className="group-row__chevron" />
        </Link>
      </li>
    );
  };

  return (
    <div className="page">
      <div className="page-head">
        <h1 className="large-title">Trips</h1>
        <button type="button" className="primary" onClick={() => setCreating(true)}>
          New trip
        </button>
      </div>

      {isLoading ? (
        <ul className="group" aria-busy="true">
          {[0, 1, 2].map((i) => (
            <li key={i} className="group-row">
              <span className="skel skel--text" style={{ width: `${40 + i * 12}%` }}>
                &nbsp;
              </span>
            </li>
          ))}
        </ul>
      ) : trips.length === 0 ? (
        <div className="empty-state">
          <p className="empty-state__title">No trips yet</p>
          <p className="empty-state__hint">
            Make one for a trip, a dinner, or any shared bill.
          </p>
        </div>
      ) : (
        <ul className="group">{trips.map((trip) => tripRow(trip))}</ul>
      )}

      {archivedTrips.length > 0 && (
        <section>
          <button
            type="button"
            className="button-plain section-toggle"
            onClick={() => setArchivedOpen((v) => !v)}
            aria-expanded={archivedOpen}
          >
            {archivedOpen ? "Hide archived" : `Archived (${archivedTrips.length})`}
          </button>
          {archivedOpen && (
            <ul className="group">{archivedTrips.map((trip) => tripRow(trip, true))}</ul>
          )}
        </section>
      )}

      <SidePanel open={creating} title="New trip" closeLabel="Cancel" onClose={closeCreate}>
          <form onSubmit={handleSubmit} className="tl-form">
            <div className="input-group">
              <label htmlFor="trip-name">Name</label>
              <input
                id="trip-name"
                value={form.name}
                onChange={(event) =>
                  setForm((prev) => ({ ...prev, name: event.target.value }))
                }
                placeholder="Weekend in Tahoe"
                autoFocus
              />
            </div>

            <div className="input-group">
              <label>
                Dates{" "}
                <span
                  className="muted"
                  style={{ fontSize: "0.8rem", fontWeight: 400 }}
                >
                  · optional
                </span>
              </label>
              <div className="input-row">
                <input
                  type="date"
                  value={form.startDate}
                  onChange={(event) =>
                    setForm((prev) => ({
                      ...prev,
                      startDate: event.target.value
                    }))
                  }
                />
                <input
                  type="date"
                  value={form.endDate}
                  onChange={(event) =>
                    setForm((prev) => ({
                      ...prev,
                      endDate: event.target.value
                    }))
                  }
                />
              </div>
            </div>

            
            <div className="input-group">
              <label>
                Invite people
                <span
                  className="muted"
                  style={{ fontSize: "0.8rem", fontWeight: 400 }}
                >
                  {" "}
                  · optional
                </span>
              </label>
              <div className="input-row">
                <input
                  value={searchTerm}
                  onChange={(event) => setSearchTerm(event.target.value)}
                  placeholder="Search by email"
                  onKeyDown={(event) => {
                    if (event.key === "Enter") {
                      event.preventDefault();
                      runSearch();
                    }
                  }}
                />
                <button
                  type="button"
                  className="secondary"
                  disabled={searchMutation.isPending}
                  onClick={runSearch}
                >
                  {searchMutation.isPending ? "Searching…" : "Search"}
                </button>
              </div>

              {searchMessage && (
                <p className="tl-form__msg muted">{searchMessage}</p>
              )}

              {searchResults.length > 0 && (
                <div className="tl-search-results">
                  {searchResults.map((user) => {
                    const name = user.displayName ?? user.email ?? "Unnamed";
                    const palette = seedAvatar(user.userId);
                    const added = selectedMembers.some(
                      (member) => member.userId === user.userId
                    );
                    return (
                      <div key={user.userId} className="tl-search-result">
                        <div
                          className="tl-search-result__avatar"
                          style={{
                            background: palette.bg,
                            color: palette.fg
                          }}
                          aria-hidden="true"
                        >
                          {getInitials(name)}
                        </div>
                        <div className="tl-search-result__body">
                          <span className="tl-search-result__name">{name}</span>
                          {user.email && (
                            <span className="tl-search-result__email">
                              {user.email}
                            </span>
                          )}
                        </div>
                        <button
                          type="button"
                          className="tl-search-result__add"
                          onClick={() => addSelectedMember(user)}
                          disabled={added}
                        >
                          {added ? "Added" : "Add"}
                        </button>
                      </div>
                    );
                  })}
                </div>
              )}

              {selectedMembers.length > 0 && (
                <>
                  <p className="tl-chips__label">
                    Adding {selectedMembers.length}
                  </p>
                  <div className="tl-chips">
                    {selectedMembers.map((member) => {
                      const name =
                        member.displayName ??
                        member.email ??
                        member.userId;
                      const palette = seedAvatar(member.userId);
                      return (
                        <span
                          key={member.userId}
                          className="tl-chip"
                          title={member.email ?? undefined}
                        >
                          <span
                            className="tl-chip__avatar"
                            style={{
                              background: palette.bg,
                              color: palette.fg
                            }}
                            aria-hidden="true"
                          >
                            {getInitials(name)}
                          </span>
                          <span className="tl-chip__name">{name}</span>
                          <button
                            type="button"
                            className="tl-chip__remove"
                            onClick={() =>
                              removeSelectedMember(member.userId)
                            }
                            aria-label={`Remove ${name}`}
                          >
                            ×
                          </button>
                        </span>
                      );
                    })}
                  </div>
                </>
              )}
            </div>

            {error && <p className="tl-form__error">{error}</p>}

            <button
              type="submit"
              className="primary tl-form__submit"
              disabled={createMutation.isPending}
            >
              {createMutation.isPending ? "Creating…" : "Create trip"}
            </button>
          </form>
      </SidePanel>
    </div>
  );
};

export default TripListPage;
