/// Interaction gesture types.
/// Open enumeration: new gesture kinds can be appended in future versions.
/// Domains that don't recognize a particular kind simply won't register handlers for it.
enum GestureKind {
  tap,
  dragStart,
  dragUpdate,
  dragEnd,
  hoverEnter,
  hoverExit,
  longPress,
}
