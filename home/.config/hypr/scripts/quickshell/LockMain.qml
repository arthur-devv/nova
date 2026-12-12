import "lock"

// Entry file for the separate locker instance started by `nova-lock`.  It sits
// in the shell folder so that the Nova singletons (NovaColors, NovaScale) are
// found; the locker itself is lock/LockShell.qml.
LockShell {}
