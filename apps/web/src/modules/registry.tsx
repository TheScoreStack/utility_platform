import type { ReactNode } from "react";
import {
  CalendarGlyph,
  ClockGlyph,
  GlobeGlyph,
  LedgerGlyph,
  ReceiptGlyph
} from "../components/icons/ToolIcons";

export interface ModuleDefinition {
  id: string;
  name: string;
  /** What the top bar and home tiles call it. */
  shortName: string;
  /** One line, shown under the name on the home list. */
  description: string;
  path: string;
  icon: ReactNode;
  /** Icon tile color on the home list. */
  tint: string;
  restricted?: boolean;
}

export const modules: ModuleDefinition[] = [
  {
    id: "group-expenses",
    name: "Group Expenses",
    shortName: "Trips",
    description: "Split costs on trips and see who owes what",
    path: "/group-expenses",
    icon: <ReceiptGlyph />,
    tint: "#34c759"
  },
  {
    id: "atlas",
    name: "Atlas",
    shortName: "Atlas",
    description: "Every place you've been, on one map",
    path: "/atlas",
    icon: <GlobeGlyph />,
    tint: "#007aff"
  },
  {
    id: "meet",
    name: "Stack Meet",
    shortName: "Meet",
    description: "Find a time that works for everyone",
    path: "/meet",
    icon: <CalendarGlyph />,
    tint: "#ff9500"
  },
  {
    id: "harmony-ledger",
    name: "Harmony Collective",
    shortName: "Harmony",
    description: "Donations, expenses and reimbursements",
    path: "/harmony-ledger/overview",
    icon: <LedgerGlyph />,
    tint: "#af52de",
    restricted: true
  },
  {
    id: "stack-time",
    name: "Stack Time",
    shortName: "Stack Time",
    description: "Hours worked on Stack Technologies projects",
    path: "/stack-time",
    icon: <ClockGlyph />,
    tint: "#5856d6",
    restricted: true
  }
];
