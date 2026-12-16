import { createContext, useContext, useMemo, type ReactNode } from "react";

/** Avatar fill for the signed-in person. Everyone else gets a palette colour. */
export const YOU_COLOR = "#636366";

// Dark enough for a white initial at 4.5:1, distinct in lightness as well as hue.
const PALETTE = ["#5753D6", "#C8326A", "#1F7A70", "#A15C00", "#2F6FB5", "#8E44AD", "#3D7A1F", "#B03A2E"];

/** Strips the " (you)" suffix membersById adds, and keeps the first word. */
export const firstName = (name: string | undefined) =>
  (name ?? "").replace(/\s*\(you\)\s*$/, "").trim().split(/\s+/)[0] || "Someone";

export const initialsOf = (name: string | undefined) =>
  (name ?? "")
    .replace(/\s*\(you\)\s*$/, "")
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map((part) => part[0]?.toUpperCase() ?? "")
    .join("") || "?";

/** "Jordan", "Jordan and Priya", "Jordan, Priya and Maya", "Jordan, Priya and 3 others". */
export const joinNames = (names: string[]) => {
  if (names.length === 0) return "";
  if (names.length === 1) return names[0];
  if (names.length <= 3) return `${names.slice(0, -1).join(", ")} and ${names[names.length - 1]}`;
  return `${names.slice(0, 2).join(", ")} and ${names.length - 2} others`;
};

interface PeopleValue {
  colorOf: (memberId: string | undefined) => string;
  currentUserId?: string;
}

const PeopleContext = createContext<PeopleValue>({ colorOf: () => YOU_COLOR });

/** Gives every member a stable colour for the page: the order they were added in. */
export const PeopleProvider = ({
  memberIds,
  currentUserId,
  children
}: {
  memberIds: string[];
  currentUserId?: string;
  children: ReactNode;
}) => {
  const value = useMemo<PeopleValue>(() => {
    const others = memberIds.filter((id) => id !== currentUserId);
    const map = new Map<string, string>();
    others.forEach((id, index) => map.set(id, PALETTE[index % PALETTE.length]));
    return {
      currentUserId,
      colorOf: (memberId) =>
        !memberId || memberId === currentUserId ? YOU_COLOR : map.get(memberId) ?? PALETTE[0]
    };
  }, [memberIds, currentUserId]);
  return <PeopleContext.Provider value={value}>{children}</PeopleContext.Provider>;
};

export const usePeople = () => useContext(PeopleContext);

export const PersonAvatar = ({
  memberId,
  name,
  size = 36
}: {
  memberId?: string;
  name?: string;
  size?: number;
}) => {
  const { colorOf } = usePeople();
  return (
    <span
      className="avatar"
      aria-hidden="true"
      style={{
        width: size,
        height: size,
        background: colorOf(memberId),
        fontSize: Math.round(size * 0.4)
      }}
    >
      {initialsOf(name).slice(0, size < 40 ? 1 : 2)}
    </span>
  );
};
