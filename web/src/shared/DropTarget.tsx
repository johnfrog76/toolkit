import { useCallback, useEffect, useRef, useState } from "react";
import type { DragEvent, HTMLAttributes, ReactNode } from "react";
import { makeStyles, mergeClasses, tokens } from "@fluentui/react-components";

// A place a dragged thing can be dropped: the Board's lane target, lifted so
// every page that takes a drop draws it the same way.
//
// - It takes ONE drag type (`accepts`, a MIME-like string the drag sets on its
//   dataTransfer), so a drag from one page is never taken by another's target.
// - `outlined` draws the dashed brand outline: while a drag of that type is
//   under way, or always, for a target that is nothing but a target.
// - Under the dragged thing it turns solid brand with the brand tint, and
//   carries `data-over`, so a page can grow its own extras from it.
// - It counts dragenter against dragleave, so moving over a child of the
//   target does not flicker the highlight off and on.
// - `disabled` refuses the drop (dropEffect "none") and draws no outline.
//
// The hook is the behaviour; the component is the hook on a div. A page whose
// target is already a button spreads the hook's props on it and takes the two
// classes from useDropTargetStyles.

export const useDropTargetStyles = makeStyles({
  outlined: { border: `1px dashed ${tokens.colorBrandStroke1}` },
  over: {
    backgroundColor: tokens.colorBrandBackground2,
    border: `2px solid ${tokens.colorBrandStroke1}`,
  },
});

export interface DropTargetOptions {
  /** The drag type this target takes. */
  accepts: string;
  onDrop: (e: DragEvent<HTMLElement>) => void;
  /** Refuse the drop, and draw no highlight. */
  disabled?: boolean;
  /** What the pointer says over the target; the browser's default when absent. */
  dropEffect?: DataTransfer["dropEffect"];
}

export interface DropTargetHandlers {
  onDragEnter: (e: DragEvent<HTMLElement>) => void;
  onDragOver: (e: DragEvent<HTMLElement>) => void;
  onDragLeave: (e: DragEvent<HTMLElement>) => void;
  onDrop: (e: DragEvent<HTMLElement>) => void;
  "data-over"?: string;
}

const carries = (e: DragEvent<HTMLElement>, type: string): boolean =>
  Array.from(e.dataTransfer?.types ?? []).includes(type);

/** The drop behaviour: whether the drag is over the target, and the handlers that know. */
export function useDropTarget({
  accepts,
  onDrop,
  disabled = false,
  dropEffect,
}: DropTargetOptions): {
  over: boolean;
  dropProps: DropTargetHandlers;
} {
  const depth = useRef(0);
  const [over, setOver] = useState(false);
  const reset = useCallback(() => {
    depth.current = 0;
    setOver(false);
  }, []);

  // A drag that ends anywhere -- dropped elsewhere, or Esc -- ends the highlight,
  // even when the browser sent no dragleave to balance the count.
  useEffect(() => {
    if (!over) return;
    window.addEventListener("dragend", reset);
    window.addEventListener("drop", reset);
    return () => {
      window.removeEventListener("dragend", reset);
      window.removeEventListener("drop", reset);
    };
  }, [over, reset]);
  useEffect(() => {
    if (disabled) reset(); // eslint-disable-line react-hooks/set-state-in-effect
  }, [disabled, reset]);

  const dropProps: DropTargetHandlers = {
    onDragEnter: (e) => {
      if (!carries(e, accepts) || disabled) return;
      e.preventDefault();
      depth.current += 1;
      setOver(true);
    },
    onDragOver: (e) => {
      if (!carries(e, accepts)) return;
      if (disabled) {
        if (e.dataTransfer) e.dataTransfer.dropEffect = "none";
        return;
      }
      e.preventDefault();
      if (dropEffect && e.dataTransfer) e.dataTransfer.dropEffect = dropEffect;
      // A drag that began over a child entered it first: the target is still under it.
      if (!over) {
        depth.current = Math.max(depth.current, 1);
        setOver(true);
      }
    },
    onDragLeave: (e) => {
      if (!carries(e, accepts)) return;
      depth.current = Math.max(0, depth.current - 1);
      if (depth.current === 0) setOver(false);
    },
    onDrop: (e) => {
      e.preventDefault();
      reset();
      if (!disabled && carries(e, accepts)) onDrop(e);
    },
  };
  if (over) dropProps["data-over"] = "";
  return { over, dropProps };
}

export interface DropTargetProps
  extends
    Omit<HTMLAttributes<HTMLDivElement>, "onDrop" | "onDragEnter" | "onDragOver" | "onDragLeave">,
    DropTargetOptions {
  /** Draw the dashed brand outline. */
  outlined?: boolean;
  children?: ReactNode;
}

/** A div that takes a drop, in the drop zone's look. */
export function DropTarget({
  accepts,
  onDrop,
  disabled,
  dropEffect,
  outlined = false,
  className,
  children,
  ...rest
}: DropTargetProps) {
  const styles = useDropTargetStyles();
  const { over, dropProps } = useDropTarget({ accepts, onDrop, disabled, dropEffect });
  return (
    <div
      {...rest}
      {...dropProps}
      className={mergeClasses(
        className,
        outlined && !disabled && styles.outlined,
        over && styles.over,
      )}
    >
      {children}
    </div>
  );
}
