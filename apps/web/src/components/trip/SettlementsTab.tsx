import { useEffect, useMemo, useState } from "react";
import SettlementForm, { type SettlementPrefill } from "../SettlementForm";
import { formatDate } from "../../lib/tripFormat";
import { buildPaymentLink, orderedPayableMethods } from "../../lib/paymentLinks";
import type { SettlementSuggestion } from "../../lib/settlementSuggestions";
import { SidePanel } from "./SidePanel";
import { RecentlyDeletedList } from "./RecentlyDeletedList";
import type { BalanceRow, PaymentMethods, Settlement, TripSummary } from "../../types";
import { PersonAvatar, firstName } from "../../lib/people";
import { paymentCountPhrase } from "./TripBalancePanel";

interface SettlementsTabProps {
  currency: string;
  members: TripSummary["members"];
  settlements: TripSummary["settlements"];
  pendingSettlements: TripSummary["settlements"];
  balances: BalanceRow[];
  settlementSuggestions: SettlementSuggestion[];
  onRecord: (payload: {
    fromMemberId: string;
    toMemberId: string;
    amount: number;
    note?: string;
  }) => Promise<unknown>;
  isRecording: boolean;
  onConfirm: (settlementId: string, confirmed: boolean) => void;
  confirmPending: boolean;
  membersById: Record<string, string>;
  onDelete: (settlementId: string, label: string) => Promise<void>;
  deletePending: boolean;
  deletingSettlementId?: string;
  onUpdate: (
    settlementId: string,
    amount: number,
    note: string
  ) => Promise<unknown>;
  updatePending: boolean;
  currentUserId?: string;
  ownerId: string;
  paymentMethodsByMember: Record<string, PaymentMethods>;
  prefill?: SettlementPrefill | null;
  onPrefillConsumed?: () => void;
  deletedSettlements: Settlement[];
  onRestoreSettlement: (settlementId: string) => Promise<void>;
  onPurgeSettlement: (settlementId: string) => Promise<void>;
  restoringSettlementId?: string;
  purgingSettlementId?: string;
}

interface StlPayChipProps {
  method: string;
  value: string;
  href?: string | null;
}

const StlPayChip = ({ method, value, href }: StlPayChipProps) => {
  const [copied, setCopied] = useState(false);

  if (href) {
    return (
      <a
        className="stl-row__pay-method"
        href={href}
        target="_blank"
        rel="noreferrer noopener"
        title={`Open ${method} with the amount prefilled`}
      >
        <span className="stl-row__pay-key">{method}</span>
        <span>{value} ↗</span>
      </a>
    );
  }

  return (
    <button
      type="button"
      className={`stl-row__pay-method ${copied ? "stl-row__pay-method--copied" : ""}`}
      title={`Copy ${value}`}
      onClick={async () => {
        try {
          await navigator.clipboard.writeText(value);
          setCopied(true);
          setTimeout(() => setCopied(false), 1400);
        } catch {
          // clipboard write blocked — non-fatal
        }
      }}
    >
      <span className="stl-row__pay-key">{method}</span>
      <span>{copied ? "✓ copied" : value}</span>
    </button>
  );
};

export const SettlementsTab = ({
  currency,
  members,
  settlements,
  pendingSettlements,
  balances,
  settlementSuggestions,
  onRecord,
  isRecording,
  onConfirm,
  confirmPending,
  membersById,
  onDelete,
  deletePending,
  deletingSettlementId,
  onUpdate,
  updatePending,
  currentUserId,
  ownerId,
  paymentMethodsByMember,
  prefill,
  onPrefillConsumed,
  deletedSettlements,
  onRestoreSettlement,
  onPurgeSettlement,
  restoringSettlementId,
  purgingSettlementId
}: SettlementsTabProps) => {
  const settlementAmountFormatter = useMemo(
    () =>
      new Intl.NumberFormat(undefined, {
        style: "currency",
        currency,
        minimumFractionDigits: 2,
        maximumFractionDigits: 2
      }),
    [currency]
  );

  const [editingId, setEditingId] = useState<string | null>(null);
  const [editAmount, setEditAmount] = useState("");
  const [editNote, setEditNote] = useState("");
  const [editError, setEditError] = useState<string | null>(null);

  const startEditing = (settlement: Settlement) => {
    setEditingId(settlement.settlementId);
    setEditAmount(settlement.amount.toFixed(2));
    setEditNote(settlement.note ?? "");
    setEditError(null);
  };

  const saveEdit = async (settlementId: string) => {
    const amount = Number.parseFloat(editAmount.replace(",", "."));
    if (!Number.isFinite(amount) || amount <= 0) {
      setEditError("Enter an amount greater than zero.");
      return;
    }
    try {
      await onUpdate(settlementId, Math.round(amount * 100) / 100, editNote.trim());
      setEditingId(null);
    } catch (error) {
      setEditError(
        error instanceof Error ? error.message : "Could not save the changes."
      );
    }
  };

  const [recordOpen, setRecordOpen] = useState(false);
  const [cardPrefill, setCardPrefill] = useState<SettlementPrefill | null>(null);
  const activePrefill = cardPrefill ?? prefill ?? null;
  // "Record" on a suggested payment hands over a prefill; the form has to be
  // open to consume it.
  useEffect(() => {
    if (activePrefill) setRecordOpen(true);
  }, [activePrefill]);
  const recordSuggestion = (s: SettlementSuggestion) =>
    setCardPrefill({ from: s.from, to: s.to, amount: s.amount, nonce: Date.now() });
  const nameOf = (memberId: string) =>
    memberId === currentUserId ? "You" : firstName(membersById[memberId]);
  const mine = settlementSuggestions.filter(
    (s) => s.from === currentUserId || s.to === currentUserId
  );
  const others = settlementSuggestions.filter(
    (s) => s.from !== currentUserId && s.to !== currentUserId
  );
  const recordAndClose = async (payload: Parameters<typeof onRecord>[0]) => {
    const result = await onRecord(payload);
    setRecordOpen(false);
    return result;
  };

  return (
    <div className="page settle">
      <header className="settle__intro">
        <h2 className="settle__title">Settle up</h2>
        <p className="plain-section__note">
          {settlementSuggestions.length === 0
            ? "Everyone’s settled up."
            : `${paymentCountPhrase(settlementSuggestions.length, "clear every balance")}.`}
        </p>
      </header>

      {mine.map((s) => {
        const youPay = s.from === currentUserId;
        const other = youPay ? s.to : s.from;
        const methods = youPay ? orderedPayableMethods(paymentMethodsByMember[other]) : [];
        return (
          <section key={`${s.from}-${s.to}`} className="pay-card">
            <div className="pay-card__people" aria-hidden="true">
              <PersonAvatar memberId={s.from} name={membersById[s.from]} size={40} />
              <svg viewBox="0 0 28 16" width="28" height="16" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round" strokeLinejoin="round">
                <path d="M2 8h22M18 2l6 6-6 6" />
              </svg>
              <PersonAvatar memberId={s.to} name={membersById[s.to]} size={40} />
            </div>
            <p className="pay-card__label">
              {youPay ? `You pay ${nameOf(other)}` : `${nameOf(other)} pays you`}
            </p>
            <p className="pay-card__amount money">{settlementAmountFormatter.format(s.amount)}</p>
            {methods.length > 0 && (
              <div className="stl-row__pay-methods pay-card__methods">
                {methods.map(([method, value]) => (
                  <StlPayChip
                    key={method}
                    method={method}
                    value={value}
                    href={buildPaymentLink(method, value, s.amount, currency, "Settle up")}
                  />
                ))}
              </div>
            )}
            <button type="button" className="button-ink pay-card__action" onClick={() => recordSuggestion(s)}>
              {youPay ? "Mark as paid" : "Record payment"}
            </button>
          </section>
        );
      })}

      {others.length > 0 && (
        <section className="plain-section">
          <h3 className="section-title-lg">{mine.length > 0 ? "Everyone else" : "Payments"}</h3>
          <ul className="plain-list plain-list--avatars">
            {others.map((s) => (
              <li key={`${s.from}-${s.to}`} className="plain-row">
                <span className="avatar-pair" aria-hidden="true">
                  <PersonAvatar memberId={s.from} name={membersById[s.from]} />
                  <PersonAvatar memberId={s.to} name={membersById[s.to]} size={32} />
                </span>
                <span className="plain-row__body">
                  <span className="plain-row__text">
                    <span className="plain-row__title">{nameOf(s.from)} pays {nameOf(s.to)}</span>
                    <span className="plain-row__sub">Not paid yet</span>
                  </span>
                  <span className="plain-row__end">
                    <span className="money">{settlementAmountFormatter.format(s.amount)}</span>
                    <button type="button" className="button-plain" onClick={() => recordSuggestion(s)}>
                      Record
                    </button>
                  </span>
                </span>
              </li>
            ))}
          </ul>
        </section>
      )}

      <section className="plain-section">
        <div className="settle__head">
          <h3 className="section-title-lg">Paid</h3>
          <button type="button" className="button-plain" onClick={() => setRecordOpen(true)}>
            Record a payment
          </button>
        </div>
        {settlements.length === 0 ? (
          <p className="plain-section__note">Payments show up here once someone marks one as paid.</p>
        ) : (
          <ul className="group">
            {settlements.map((settlement) => {
              const fromName = membersById[settlement.fromMemberId] ?? settlement.fromMemberId;
              const toName = membersById[settlement.toMemberId] ?? settlement.toMemberId;
              const isFromUser = currentUserId === settlement.fromMemberId;
              const isToUser = currentUserId === settlement.toMemberId;
              const confirmed = Boolean(settlement.confirmedAt);
              const recipientMethods = paymentMethodsByMember[settlement.toMemberId];
              const payableMethods = orderedPayableMethods(recipientMethods);
              const showPayPanel =
                !confirmed && isFromUser && payableMethods.length > 0;

              // Mirrors the server rules: participants, whoever recorded it,
              // or the trip owner can edit/delete; confirming is for the
              // participants or the owner.
              const isOwner = currentUserId === ownerId;
              const canModify =
                isFromUser ||
                isToUser ||
                isOwner ||
                currentUserId === settlement.createdBy;
              const canConfirm = isFromUser || isToUser || isOwner;
              const isEditing = editingId === settlement.settlementId;

              const confirmLabel = isFromUser
                ? "I paid this"
                : isToUser
                  ? "Confirm received"
                  : "Mark confirmed";
              const headline = isFromUser
                ? `You paid ${toName}`
                : isToUser
                  ? `${fromName} paid you`
                  : `${fromName} paid ${toName}`;

              return (
                <li key={settlement.settlementId} className="stl-item">
                  <div className="stl-item__main">
                    <span className="group-row__text">
                      <span className="group-row__title">{headline}</span>
                      <span className="group-row__sub">
                        {formatDate(settlement.createdAt)}
                        {", "}
                        <span className={confirmed ? "" : "is-owe"}>
                          {confirmed ? "Confirmed" : "Waiting for confirmation"}
                        </span>
                        {settlement.note ? `, “${settlement.note}”` : ""}
                      </span>
                    </span>
                    <span className="stl-item__amount">
                      {settlementAmountFormatter.format(settlement.amount)}
                    </span>
                  </div>

                  {showPayPanel && (
                    <div className="stl-row__pay-panel">
                      <span className="stl-row__pay-label">Pay {toName} via</span>
                      <div className="stl-row__pay-methods">
                        {payableMethods.map(([method, value]) => (
                          <StlPayChip
                            key={method}
                            method={
                              method === recipientMethods?.primary
                                ? `${method} ★`
                                : method
                            }
                            value={value}
                            href={buildPaymentLink(
                              method,
                              value,
                              settlement.amount,
                              settlement.currency || currency,
                              settlement.note || "Settle up"
                            )}
                          />
                        ))}
                      </div>
                    </div>
                  )}

                  {isEditing ? (
                    <div
                      className="stl-row__actions"
                      style={{ flexWrap: "wrap", gap: "0.5rem", alignItems: "center" }}
                    >
                      <input
                        type="text"
                        inputMode="decimal"
                        value={editAmount}
                        onChange={(event) => setEditAmount(event.target.value)}
                        aria-label="Amount"
                        style={{ width: "6.5rem" }}
                      />
                      <input
                        type="text"
                        value={editNote}
                        onChange={(event) => setEditNote(event.target.value)}
                        placeholder="Note (optional)"
                        aria-label="Note"
                        style={{ flex: "1 1 10rem", minWidth: "8rem" }}
                      />
                      <button
                        type="button"
                        className="primary"
                        disabled={updatePending}
                        onClick={() => {
                          void saveEdit(settlement.settlementId);
                        }}
                      >
                        {updatePending ? "Saving…" : "Save"}
                      </button>
                      <button
                        type="button"
                        className="secondary"
                        disabled={updatePending}
                        onClick={() => setEditingId(null)}
                      >
                        Cancel
                      </button>
                      {confirmed && (
                        <span className="muted" style={{ fontSize: "0.8rem", width: "100%" }}>
                          Changing the amount resets the confirmation — it will
                          need to be confirmed again.
                        </span>
                      )}
                      {editError && (
                        <span style={{ color: "var(--red)", fontSize: "0.8rem", width: "100%" }}>
                          {editError}
                        </span>
                      )}
                    </div>
                  ) : (
                    <div className="stl-row__actions">
                      {!confirmed && canConfirm && (
                        <button
                          type="button"
                          className="button-plain"
                          disabled={confirmPending}
                          onClick={() => onConfirm(settlement.settlementId, true)}
                        >
                          {confirmLabel}
                        </button>
                      )}
                      {confirmed && canConfirm && (
                        <button
                          type="button"
                          className="button-plain"
                          disabled={confirmPending}
                          onClick={() => onConfirm(settlement.settlementId, false)}
                        >
                          Mark pending
                        </button>
                      )}
                      {canModify && (
                        <>
                          <button
                            type="button"
                            className="button-plain"
                            title="Change the amount or note"
                            onClick={() => startEditing(settlement)}
                          >
                            Edit
                          </button>
                          <button
                            type="button"
                            className="button-destructive"
                            disabled={deletePending && deletingSettlementId === settlement.settlementId}
                            title="Move to Recently deleted (undoable for now)"
                            onClick={() => {
                              onDelete(settlement.settlementId, `${fromName} → ${toName}`).catch(() => {});
                            }}
                          >
                            Delete
                          </button>
                        </>
                      )}
                    </div>
                  )}
                </li>
              );
            })}
          </ul>
        )}
        {pendingSettlements.length > 0 && (
          <p className="settle__footnote">
            Payments count toward balances once they’re confirmed.
          </p>
        )}
        <RecentlyDeletedList
          label="Settlements"
          emptyHint={`${deletedSettlements.length} item${deletedSettlements.length === 1 ? "" : "s"}`}
          items={deletedSettlements.map((settlement) => {
            const from = membersById[settlement.fromMemberId] ?? settlement.fromMemberId;
            const to = membersById[settlement.toMemberId] ?? settlement.toMemberId;
            return {
              id: settlement.settlementId,
              title: (
                <>
                  <strong>{settlementAmountFormatter.format(settlement.amount)}</strong> · {from} → {to}
                </>
              ),
              meta: `Deleted ${settlement.deletedAt ? formatDate(settlement.deletedAt) : ""}`
            };
          })}
          onRestore={onRestoreSettlement}
          onPurge={onPurgeSettlement}
          restoringId={restoringSettlementId}
          purgingId={purgingSettlementId}
        />
      </section>

      <SidePanel
        open={recordOpen}
        title="Record a payment"
        closeLabel="Cancel"
        onClose={() => {
          setRecordOpen(false);
          setCardPrefill(null);
        }}
      >
        <SettlementForm
          members={members}
          currency={currency}
          isSubmitting={isRecording}
          onSubmit={recordAndClose}
          currentUserId={currentUserId}
          paymentMethods={paymentMethodsByMember}
          memberBalances={Object.fromEntries(balances.map((balance) => [balance.memberId, balance.balance]))}
          settlementSuggestions={settlementSuggestions}
          prefill={activePrefill}
          onPrefillConsumed={() => {
            setCardPrefill(null);
            onPrefillConsumed?.();
          }}
        />
      </SidePanel>
    </div>
  );
};
