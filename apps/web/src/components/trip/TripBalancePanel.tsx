// Who owes whom, at a glance: your position in words and one big number, then
// a bar per person (right of the line gets money back, left owes), then the
// shortest set of payments that clears the trip.

import { useMemo } from "react";
import type { SettlementSuggestion } from "../../lib/settlementSuggestions";
import type { BalanceRow } from "../../types";
import { firstName } from "../../lib/people";

interface TripBalancePanelProps {
  balances: BalanceRow[];
  membersById: Record<string, string>;
  suggestions: SettlementSuggestion[];
  currency: string;
  currentUserId?: string;
  onSettleUp?: () => void;
}

const EPSILON = 0.005;
const NUMBER_WORDS = ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"];

export const paymentCountPhrase = (count: number, verb: string) =>
  `${NUMBER_WORDS[count] ?? count} ${count === 1 ? "payment" : "payments"} ${verb}`;

export const positionLabel = (
  net: number,
  suggestions: SettlementSuggestion[],
  currentUserId: string | undefined,
  membersById: Record<string, string>
) => {
  if (Math.abs(net) < EPSILON) return null;
  if (net < 0) {
    const mine = suggestions.filter((s) => s.from === currentUserId);
    return mine.length === 1 ? `You owe ${firstName(membersById[mine[0].to])}` : "You owe";
  }
  const mine = suggestions.filter((s) => s.to === currentUserId);
  return mine.length === 1 ? `${firstName(membersById[mine[0].from])} owes you` : "You’re owed";
};

export const TripBalancePanel = ({
  balances,
  membersById,
  suggestions,
  currency,
  currentUserId,
  onSettleUp
}: TripBalancePanelProps) => {
  const money = useMemo(
    () =>
      new Intl.NumberFormat(undefined, {
        style: "currency",
        currency,
        minimumFractionDigits: 2,
        maximumFractionDigits: 2
      }),
    [currency]
  );

  const net = balances.find((row) => row.memberId === currentUserId)?.balance ?? 0;
  const label = positionLabel(net, suggestions, currentUserId, membersById);

  const rows = useMemo(
    () => [...balances].sort((a, b) => b.balance - a.balance),
    [balances]
  );
  const max = Math.max(0, ...rows.map((row) => Math.abs(row.balance)));
  const hasActivity = max >= EPSILON;

  const nameOf = (memberId: string) =>
    memberId === currentUserId ? "You" : firstName(membersById[memberId]);

  // Your own payments first, then everyone else's.
  const plan = [...suggestions].sort((a, b) => {
    const mine = (s: SettlementSuggestion) => (s.from === currentUserId || s.to === currentUserId ? 0 : 1);
    return mine(a) - mine(b);
  });

  return (
    <section className="balance" aria-label="Balances">
      {label ? (
        <>
          <p className="balance__label">{label}</p>
          <p className="balance__figure">{money.format(Math.abs(net))}</p>
        </>
      ) : (
        <>
          <p className="balance__label">{hasActivity ? "Your balance" : "Balances"}</p>
          <p className="balance__figure balance__figure--quiet">
            {hasActivity ? "Settled up" : "Nothing yet"}
          </p>
        </>
      )}

      {hasActivity && (
        <ul className="balance-chart">
          {rows.map((row) => {
            const positive = row.balance >= 0;
            const width = `${((Math.abs(row.balance) / max) * 50).toFixed(2)}%`;
            const zero = Math.abs(row.balance) < EPSILON;
            return (
              <li key={row.memberId} className="balance-chart__row">
                <span
                  className={`balance-chart__name${row.memberId === currentUserId ? " is-you" : ""}`}
                >
                  {nameOf(row.memberId)}
                </span>
                <span className="balance-chart__track" aria-hidden="true">
                  {!zero && (
                    <span
                      className={`balance-chart__bar ${positive ? "is-owed-bg" : "is-owe-bg"}`}
                      style={positive ? { left: "50%", width } : { right: "50%", width }}
                    />
                  )}
                </span>
                <span className={`balance-chart__amount ${zero ? "" : positive ? "is-owed" : "is-owe"}`}>
                  {zero ? "settled" : `${positive ? "+" : "−"}${money.format(Math.abs(row.balance))}`}
                </span>
              </li>
            );
          })}
        </ul>
      )}

      {plan.length > 0 && (
        <div className="balance-plan">
          <h3 className="balance-plan__title">{paymentCountPhrase(plan.length, "settle it")}</h3>
          <ul className="balance-plan__list">
            {plan.map((s) => {
              const mine = s.from === currentUserId || s.to === currentUserId;
              const text =
                s.from === currentUserId
                  ? `You pay ${nameOf(s.to)}`
                  : s.to === currentUserId
                    ? `${nameOf(s.from)} pays you`
                    : `${nameOf(s.from)} pays ${nameOf(s.to)}`;
              return (
                <li key={`${s.from}-${s.to}`} className={`balance-plan__row${mine ? " is-mine" : ""}`}>
                  <span>{text}</span>
                  <span className="money">{money.format(s.amount)}</span>
                </li>
              );
            })}
          </ul>
        </div>
      )}

      {onSettleUp && hasActivity && (
        <button type="button" className="button-fill balance__settle" onClick={onSettleUp}>
          Settle up
        </button>
      )}
    </section>
  );
};

export default TripBalancePanel;
