import { useCallback, useState } from "react";

/** The attribute on the node an open surface is drawn into. */
export const PORTAL_MOUNT_ATTR = "data-portal-mount";

/**
 * Where an open menu, popover or dialog is drawn: a node the shell renders at
 * the end of <main>, handed to Fluent's PortalMountNodeProvider, so the surface
 * sits inside a landmark. Fluent's default is a node at the end of <body>,
 * outside every landmark, which axe's region rule reports. Fluent's own mount
 * node is absolutely placed with its own z-index, and the shell's root makes no
 * stacking context, so a surface still paints above the page.
 *
 * It returns the node and the callback that attaches it. The node is undefined
 * until the callback has run; a surface opened before then falls back to
 * Fluent's default.
 */
export function usePortalMount(): [HTMLElement | undefined, (el: HTMLDivElement | null) => void] {
  const [node, setNode] = useState<HTMLElement | undefined>(undefined);
  const attach = useCallback((el: HTMLDivElement | null) => {
    setNode(el ?? undefined);
  }, []);
  return [node, attach];
}
