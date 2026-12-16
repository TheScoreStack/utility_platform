// Opt-in wrapper around the add-expense form.
//
// The expenses tab used to render the whole 2,500-line form as the first
// thing on the page, so every visit opened on a wall of empty inputs with
// your actual expenses pushed below it. The form now stays behind a button,
// the way the mobile app keeps it behind a sheet, and opens on demand.
//
// It also opens itself when something upstream needs it: editing an expense
// or repeating one hands over a prefill, and the form has to be mounted to
// consume it.

import { useCallback, useEffect } from "react";
import AddExpenseForm, {
  type CreateExpenseInput,
  type ExpensePrefill
} from "../AddExpenseForm";
import type { Expense, Receipt, TripMember } from "../../types";
import { SidePanel } from "./SidePanel";

interface ExpenseComposerProps {
  tripId: string;
  members: TripMember[];
  currency: string;
  receipts: Receipt[];
  isSubmitting: boolean;
  onSubmit: (payload: CreateExpenseInput) => Promise<unknown>;
  currentUserId?: string;
  prefill?: ExpensePrefill | null;
  onPrefillConsumed?: () => void;
  editingExpense: Expense | null;
  onCancelEdit: () => void;
  /** Controlled by the page so the trip header owns the "Add expense" button. */
  open: boolean;
  onOpenChange: (open: boolean) => void;
}

export const ExpenseComposer = ({
  tripId,
  members,
  currency,
  receipts,
  isSubmitting,
  onSubmit,
  currentUserId,
  prefill,
  onPrefillConsumed,
  editingExpense,
  onCancelEdit,
  open,
  onOpenChange
}: ExpenseComposerProps) => {
  // Editing or repeating an expense has to open the form: the prefill is
  // consumed by an effect inside AddExpenseForm, which only runs once mounted.
  useEffect(() => {
    if (editingExpense || prefill) onOpenChange(true);
  }, [editingExpense, prefill, onOpenChange]);

  const close = useCallback(() => {
    onOpenChange(false);
    // Leaving the form open in "edit" mode after closing would silently keep
    // the next expense pointed at the old one.
    if (editingExpense) onCancelEdit();
  }, [editingExpense, onCancelEdit, onOpenChange]);

  // Close once the expense is actually saved, so the list is what you see next.
  const handleSubmit = useCallback(
    async (payload: CreateExpenseInput) => {
      const result = await onSubmit(payload);
      onOpenChange(false);
      return result;
    },
    [onSubmit, onOpenChange]
  );

  return (
    <SidePanel
      open={open}
      wide
      closeLabel="Cancel"
      title={editingExpense ? "Edit expense" : "New expense"}
      onClose={close}
    >
      <AddExpenseForm
        tripId={tripId}
        members={members}
        currency={currency}
        receipts={receipts}
        isSubmitting={isSubmitting}
        onSubmit={handleSubmit}
        currentUserId={currentUserId}
        prefill={prefill}
        onPrefillConsumed={onPrefillConsumed}
        editingLabel={editingExpense?.description ?? null}
        editingIsDraft={Boolean(editingExpense?.draft)}
        onCancelEdit={close}
      />
    </SidePanel>
  );
};

export default ExpenseComposer;
