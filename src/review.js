// The live queue fields follow Sinyaven's MIT-0 WaniKani Queue Manipulator.
// https://greasyfork.org/scripts/462049-wanikani-queue-manipulator
function capReview(limit, retryEnabled = false) {
    if (location.origin !== "https://www.wanikani.com" || location.pathname !== "/subjects/review")
        return { state: "wrong-page" };

    const element = document.querySelector("#quiz-queue");
    const stimulus = window.Stimulus;
    const queue = element && stimulus?.getControllerForElementAndIdentifier(element, "quiz-queue")?.quizQueue;
    if (!queue || typeof queue.updateQuizProgress !== "function" || typeof queue.nextItem !== "function" ||
        !Array.isArray(queue.activeQueue) || !Array.isArray(queue.backlogQueue) || !Array.isArray(queue.remainingIds))
        return { state: "waiting" };

    const inputElement = document.querySelector('[data-controller~="quiz-input"]');
    const input = (inputElement && stimulus.getControllerForElementAndIdentifier(inputElement, "quiz-input")?.inputTarget)
        || document.querySelector("#user-response");
    const count = queue.activeQueue.length + queue.backlogQueue.length + queue.remainingIds.length;
    if (!input || !queue.activeQueue.length || count !== queue.totalItems)
        return { state: "waiting" };

    if (count > limit) {
        // nextItem needs a hydrated subject, not just an ID. Sample from
        // both pools, replacing one ID only if we drew no loaded subjects.
        const loaded = queue.activeQueue.concat(queue.backlogQueue);
        const indices = Array.from({ length: count }, (_, i) => i);
        const subjects = [];
        const ids = [];
        for (let i = 0; i < limit; ++i) {
            const j = i + Math.floor(Math.random() * (count - i));
            const index = indices[j];
            indices[j] = indices[i];
            if (index < loaded.length)
                subjects.push(loaded[index]);
            else
                ids.push(queue.remainingIds[index - loaded.length]);
        }
        if (!subjects.length) {
            subjects.push(loaded[Math.floor(Math.random() * loaded.length)]);
            ids.pop();
        }
        const capacity = queue.activeQueue.length;
        queue.activeQueue = subjects.slice(0, capacity);
        queue.backlogQueue = subjects.slice(capacity);
        queue.remainingIds = ids;
        queue.totalItems = limit;
        queue.updateQuizProgress();
        queue.nextItem();
    }

    if (retryEnabled)
        setReviewRetry(true);

    return {
        state: "ready",
        count: Math.min(count, limit),
        done: element.dataset.quizQueueDoneUrlValue || "/dashboard",
    };
}

// Use the site's native retry prompt rather than changing queue or SRS state.
function setReviewRetry(enabled) {
    const checker = window.Stimulus?.controllers?.find?.(c => c.answerChecker)?.answerChecker;
    const evaluate = checker?.evaluate;
    if (typeof evaluate !== "function")
        return;
    if (!enabled) {
        if (evaluate.wknotifyOriginal)
            checker.evaluate = evaluate.wknotifyOriginal;
        return;
    }
    if (evaluate.wknotifyOriginal)
        return;

    let pending;
    function evaluateWithRetry(...args) {
        const result = evaluate.apply(this, args);
        const previous = pending;
        pending = undefined;
        const question = args[0];
        if (result?.action !== "fail" || question?.item?.id == null ||
            typeof question.questionType !== "string" || typeof question.response !== "string")
            return result;

        const { item, questionType, response } = question;
        if (previous?.id === item.id && previous.type === questionType && previous.response === response)
            return result;

        pending = { id: item.id, type: questionType, response };
        return {
            ...result,
            action: "retry",
            message: { type: "answerException", text: "Incorrect. Edit to retry or submit again to count the miss." },
        };
    }
    evaluateWithRetry.wknotifyOriginal = evaluate;
    checker.evaluate = evaluateWithRetry;
}
