import { useState } from "react";
import { SearchGlyph } from "../icons/ToolIcons";
import type { TripSummary } from "../../types";

interface ExpenseFiltersProps {
  members: TripSummary["members"];
  membersById: Record<string, string>;
  categories: Array<{ key: string; label: string; icon: string }>;
  searchTerm: string;
  onSearchTermChange: (value: string) => void;
  memberFilter: string;
  onMemberFilterChange: (value: string) => void;
  categoryFilter: string;
  onCategoryFilterChange: (value: string) => void;
  dateFrom: string;
  onDateFromChange: (value: string) => void;
  dateTo: string;
  onDateToChange: (value: string) => void;
  filteredCount: number;
  totalCount: number;
  filteredTotal: number;
  grandTotal: number;
  formatCurrency: Intl.NumberFormat;
  onResetFilters: () => void;
}

export const ExpenseFilters = ({
  members,
  membersById,
  categories,
  searchTerm,
  onSearchTermChange,
  memberFilter,
  onMemberFilterChange,
  categoryFilter,
  onCategoryFilterChange,
  dateFrom,
  onDateFromChange,
  dateTo,
  onDateToChange,
  filteredCount,
  totalCount,
  filteredTotal,
  grandTotal,
  formatCurrency,
  onResetFilters
}: ExpenseFiltersProps) => {
  const activeFilters =
    (memberFilter !== "all" ? 1 : 0) +
    (categoryFilter !== "all" ? 1 : 0) +
    (dateFrom ? 1 : 0) +
    (dateTo ? 1 : 0);
  // Filters stay tucked away until asked for; open by default only when a
  // filter is already active (e.g. after navigating back).
  const [showFilters, setShowFilters] = useState(activeFilters > 0);
  const filtering = activeFilters > 0 || searchTerm.trim().length > 0;

  return (
    <div className="expense-filters">
      <div className="expense-filters__bar">
        <div className="expense-filters__heading">
          <h2 className="section-title-lg">Expenses</h2>
          <p className="expense-filters__total">
            {formatCurrency.format(grandTotal)} in total
          </p>
        </div>
        <div className="expense-filters__tools">
          <label className="expense-search">
            <span className="expense-search__icon" aria-hidden="true">
              <SearchGlyph />
            </span>
            <input
              className="expense-search__input"
              type="search"
              value={searchTerm}
              onChange={(event) => onSearchTermChange(event.target.value)}
              placeholder="Search expenses"
              aria-label="Search expenses"
            />
          </label>
          <button
            type="button"
            className="button-plain expense-filters__toggle"
            aria-expanded={showFilters}
            onClick={() => setShowFilters((v) => !v)}
          >
            {activeFilters > 0 ? `Filters (${activeFilters})` : "Filter"}
          </button>
        </div>
      </div>

      {showFilters && (
        <div className="expense-filters__fields">
          <label className="expense-filters__field">
            <span>Person</span>
            <select value={memberFilter} onChange={(event) => onMemberFilterChange(event.target.value)}>
              <option value="all">Anyone</option>
              {members.map((member) => (
                <option key={member.memberId} value={member.memberId}>
                  {membersById[member.memberId] ?? member.memberId}
                </option>
              ))}
            </select>
          </label>
          <label className="expense-filters__field">
            <span>Category</span>
            <select value={categoryFilter} onChange={(event) => onCategoryFilterChange(event.target.value)}>
              <option value="all">Any</option>
              {categories.map((cat) => (
                <option key={cat.key} value={cat.key}>
                  {cat.label}
                </option>
              ))}
            </select>
          </label>
          <label className="expense-filters__field">
            <span>From</span>
            <input type="date" value={dateFrom} onChange={(event) => onDateFromChange(event.target.value)} />
          </label>
          <label className="expense-filters__field">
            <span>To</span>
            <input type="date" value={dateTo} onChange={(event) => onDateToChange(event.target.value)} />
          </label>
        </div>
      )}

      {filtering && (
        <div className="expense-filters__result">
          <span>
            {filteredCount} of {totalCount}, {formatCurrency.format(filteredTotal)}
          </span>
          <button type="button" className="button-plain" onClick={onResetFilters}>
            Clear
          </button>
        </div>
      )}
    </div>
  );
};
