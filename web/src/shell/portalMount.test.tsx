import { render, screen } from "@testing-library/react";
import {
  FluentProvider,
  Menu,
  MenuItem,
  MenuList,
  MenuPopover,
  MenuTrigger,
  PortalMountNodeProvider,
  webLightTheme,
} from "@fluentui/react-components";
import { PORTAL_MOUNT_ATTR, usePortalMount } from "./portalMount";

function Shell({ open }: { open: boolean }) {
  const mount = usePortalMount();
  return (
    <FluentProvider theme={webLightTheme}>
      <PortalMountNodeProvider value={mount.node}>
        <header>
          <Menu open={open}>
            <MenuTrigger disableButtonEnhancement>
              <button type="button">Actions</button>
            </MenuTrigger>
            <MenuPopover>
              <MenuList>
                <MenuItem>Open</MenuItem>
              </MenuList>
            </MenuPopover>
          </Menu>
        </header>
        <main>
          <p>Page</p>
          <div ref={mount.ref} {...{ [PORTAL_MOUNT_ATTR]: "" }} />
        </main>
      </PortalMountNodeProvider>
    </FluentProvider>
  );
}

describe("usePortalMount", () => {
  it("draws an open menu inside <main>, the landmark, not at the end of <body>", () => {
    // Opened after the shell has mounted, as a person opens one.
    const { rerender } = render(<Shell open={false} />);
    rerender(<Shell open />);
    const menu = screen.getByRole("menu");
    expect(menu.closest("main")).not.toBeNull();
    expect(menu.closest(`[${PORTAL_MOUNT_ATTR}]`)).not.toBeNull();
  });

  it("leaves nothing in the mount node while every surface is closed", () => {
    const { container } = render(<Shell open={false} />);
    const mount = container.querySelector(`[${PORTAL_MOUNT_ATTR}]`);
    expect(mount).not.toBeNull();
    expect(screen.queryByRole("menu")).toBeNull();
  });
});
