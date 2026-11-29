/** A listener for loading activity changes. */
type Listener = () => void;

/** The number of active loading operations. */
let activeCount = 0;
/** A set of listeners for loading activity changes. */
const listeners = new Set<Listener>();

/**
 * Notifies all subscribed listeners of the current loading activity.
 */
function notifyListeners() {
  listeners.forEach((listener) => listener());
}

/**
 * Returns the number of active loading operations.
 * @returns The number of active loading operations.
 */
export function getActiveLoadingCount() {
  return activeCount;
}

/**
 * Subscribes to loading activity changes.
 * @param listener The listener to subscribe.
 * @returns A function to unsubscribe the listener.
 */
export function subscribeToLoadingActivity(listener: Listener) {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

/**
 * Begins a loading activity.
 * @returns A function to complete the loading activity.
 */
export function beginLoadingActivity() {
  activeCount += 1;
  notifyListeners();

  let isComplete = false;
  return () => {
    if (isComplete) return;
    isComplete = true;
    activeCount = Math.max(0, activeCount - 1);
    notifyListeners();
  };
}

/**
 * Executes an asynchronous action while indicating loading activity.
 * @param action a function that returns a promise
 * @returns a promise resolving to the result of the action
 */
export async function withLoadingActivity<T>(
  action: () => Promise<T>,
): Promise<T> {
  const finish = beginLoadingActivity();
  try {
    return await action();
  } finally {
    finish();
  }
}
