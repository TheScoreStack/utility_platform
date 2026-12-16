import type { TripSummary } from "../../types";
import type { ReceiptPreviewData } from "./ExpenseCard";

interface ExpensesSidebarProps {
  membersById: Record<string, string>;
  formatCurrency: Intl.NumberFormat;
  receipts: TripSummary["receipts"];
  receiptsByStatus: TripSummary["receipts"];
  receiptUsage: Map<string, string>;
  receiptPreviewCache: Record<string, ReceiptPreviewData>;
  expandedReceiptId: string | null;
  viewingReceiptId: string | null;
  onSetExpandedReceiptId: (receiptId: string | null) => void;
  onViewReceipt: (receiptId: string) => void;
}

export const ExpensesSidebar = ({
  membersById,
  formatCurrency,
  receipts,
  receiptsByStatus,
  receiptUsage,
  receiptPreviewCache,
  expandedReceiptId,
  viewingReceiptId,
  onSetExpandedReceiptId,
  onViewReceipt
}: ExpensesSidebarProps) =>
  receipts.length === 0 ? null : (
  <section className="receipts-section">
    <h2 className="section-head">Receipts</h2>
    <div>
      {receipts.length > 0 && (
        <div className="list" style={{ marginTop: "0.75rem", gap: "0.55rem" }}>
          {receiptsByStatus.map((receipt) => {
            const attachedTo = receiptUsage.get(receipt.receiptId);
            const statusTone =
              receipt.status === "COMPLETED"
                ? "var(--owed)"
                : receipt.status === "PROCESSING"
                ? "var(--owe)"
                : "var(--red)";
            const receiptPreview = receiptPreviewCache[receipt.receiptId];
            const isExpanded = expandedReceiptId === receipt.receiptId;
            return (
              <div
                key={receipt.receiptId}
                className="card"
                style={{
                  padding: "0.65rem 0.75rem",
                  display: "flex",
                  flexDirection: "column",
                  gap: "0.65rem",
                  background: "var(--surface-2)",
                  borderRadius: "0.75rem",
                  border: "1px solid rgba(var(--gray-rgb), 0.08)"
                }}
              >
                <div
                  style={{
                    display: "flex",
                    justifyContent: "space-between",
                    alignItems: "center",
                    gap: "0.75rem"
                  }}
                >
                  <div style={{ display: "flex", flexDirection: "column" }}>
                    <span style={{ fontWeight: 600 }}>{receipt.fileName}</span>
                    <span className="muted" style={{ fontSize: "0.8rem", color: statusTone }}>
                      {receipt.status.toLowerCase()}
                    </span>
                    {attachedTo && (
                      <span className="muted" style={{ fontSize: "0.8rem" }}>
                        Attached to: {attachedTo}
                      </span>
                    )}
                  </div>
                  <button
                    className="secondary"
                    style={{ paddingInline: "0.65rem", fontSize: "0.85rem" }}
                    disabled={
                      viewingReceiptId === receipt.receiptId ||
                      receipt.status !== "COMPLETED" ||
                      !receipt.storageKey
                    }
                    onClick={() => {
                      if (isExpanded) {
                        onSetExpandedReceiptId(null);
                        return;
                      }
                      if (receiptPreviewCache[receipt.receiptId]) {
                        onSetExpandedReceiptId(receipt.receiptId);
                        return;
                      }
                      onViewReceipt(receipt.receiptId);
                    }}
                  >
                    {isExpanded
                      ? "Hide preview"
                      : viewingReceiptId === receipt.receiptId
                      ? "Opening…"
                      : receipt.status === "FAILED"
                      ? "Unavailable"
                      : receiptPreviewCache[receipt.receiptId]
                      ? "Show preview"
                      : "View receipt"}
                  </button>
                </div>
                {isExpanded && (
                  <div
                    style={{
                      border: "1px solid rgba(var(--gray-rgb), 0.14)",
                      borderRadius: "0.65rem",
                      padding: "0.6rem",
                      background: "var(--inset)"
                    }}
                  >
                    {receiptPreview ? (
                      receiptPreview.type === "application/pdf" ? (
                        <iframe
                          title={receiptPreview.title}
                          src={receiptPreview.url}
                          style={{
                            border: "none",
                            width: "100%",
                            height: "220px",
                            borderRadius: "0.5rem"
                          }}
                        />
                      ) : receiptPreview.type === "image" ? (
                        <img
                          src={receiptPreview.url}
                          alt={receiptPreview.title}
                          style={{
                            maxWidth: "100%",
                            maxHeight: "280px",
                            display: "block",
                            borderRadius: "0.5rem"
                          }}
                        />
                      ) : (
                        <a
                          className="secondary"
                          href={receiptPreview.url}
                          target="_blank"
                          rel="noreferrer"
                        >
                          Open receipt in new tab
                        </a>
                      )
                    ) : (
                      <p className="muted" style={{ margin: 0 }}>
                        Loading preview…
                      </p>
                    )}
                  </div>
                )}
              </div>
            );
          })}
        </div>
      )}
    </div>
  </section>
);
