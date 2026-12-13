// Use the same clock control as a manual review. Its counter is blank
// until WaniKani activates Wrap Up, then shows the remaining item count.
function startWrapUp() {
    if (location.origin !== "https://www.wanikani.com" || location.pathname !== "/subjects/review")
        return { state: "wrong-page" };

    const clock = document.querySelector('[data-controller~="wrap-up"]');
    const input = document.querySelector('#user-response, [data-quiz-input-target~="input"]');
    if (!clock || !input || input.disabled || clock.disabled)
        return { state: "waiting" };

    const counter = clock.getElementsByClassName(clock.dataset.wrapUpCountClass)[0];
    if (!counter)
        return { state: "failed" };

    if (!counter.innerText.trim()) {
        const button = clock.querySelector('[data-action*="wrap-up#toggle"]') || clock;
        button.click();
    }
    const count = Number(counter.innerText);
    if (!Number.isInteger(count) || count < 1)
        return { state: "waiting" };

    const queue = document.querySelector("#quiz-queue");
    return { state: "ready", done: queue?.dataset.quizQueueDoneUrlValue || "/dashboard" };
}
