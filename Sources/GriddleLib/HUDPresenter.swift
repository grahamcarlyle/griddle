import CoreGraphics

/// Abstracts the HUD overlay presentation so HUDController can be tested without AppKit UI.
public protocol HUDPresenter {
    func showOverlay(on screen: ScreenInfo, layout: GridLayout, keyLabels: [String], theme: HUDTheme)
    func showDisabledOverlay(on screen: ScreenInfo, message: String, theme: HUDTheme)
    func dismiss()
    func updateHighlight(_ region: HighlightRegion?)
    func updateResizePreview(_ preview: ResizePreview?)
    func updateLayout(_ layout: GridLayout)
    func showWeightStatus()
    /// Outlines the window that will move. The frame is relative to the overlay's top left.
    func updateFocusedWindow(_ frame: CGRect?)
    /// Marks cells that other windows already fill, so that the gaps stand out.
    func updateOccupiedCells(_ cells: Set<Int>)
    func enterPrefixMode(reachableCells: [Int: String])
    func exitPrefixMode()
    func showLayoutNameBanner(_ name: String)
}
