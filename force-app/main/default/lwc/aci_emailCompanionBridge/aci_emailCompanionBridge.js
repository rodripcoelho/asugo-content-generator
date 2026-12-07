import { subscribe as empSubscribe, unsubscribe as empUnsubscribe } from 'lightning/empApi';
import USER_ID from '@salesforce/user/Id';
import saveSession from '@salesforce/apex/ACI_EmailCompanion_Controller.saveSession';
import closeSession from '@salesforce/apex/ACI_EmailCompanion_Controller.closeSession';
import pullPending from '@salesforce/apex/ACI_EmailCompanion_Controller.pullPending';
import reportResult from '@salesforce/apex/ACI_EmailCompanion_Controller.reportResult';

export function subscribe(onCommand) {
    return empSubscribe('/event/CO_Email_Companion_Command__e', -1, (event) => {
        if (event?.data?.payload?.T_User_Id__c === USER_ID) onCommand();
    });
}
export function unsubscribe(subscription) {
    return subscription ? empUnsubscribe(subscription, () => {}) : Promise.resolve();
}

// Serialize drains and session writes. Retry acknowledgements without replaying
// HTML mutations; server claims protect against competing editor instances.
export function createBridge({ getSession, canApply, applyCommand, onError = () => {} }) {
    let stopped = false;
    let subscription;
    let draining;
    let saving;
    let saveAgain = false;
    let ownedSession = false;
    const completed = new Map();
    const acknowledgements = new Map();
    const active = () => !stopped; // keep running in background tabs: the agent panel may hide the editor
    const heartbeat = () => {
        if (!active()) return Promise.resolve();
        if (saving) { saveAgain = true; return saving; }
        saving = (async () => {
            do {
                saveAgain = false;
                const session = getSession();
                if (!active()) break;
                if (!session?.contentId) {
                    if (ownedSession) {
                        await closeSession();
                        ownedSession = false;
                    }
                    break;
                }
                await saveSession({ sessionJson: JSON.stringify(session) });
                ownedSession = true;
            } while (saveAgain && active());
        })().catch(onError).finally(() => { saving = null; });
        return saving;
    };
    const acknowledge = async () => {
        for (const [correlationId, result] of acknowledgements) {
            try {
                await reportResult({ correlationId, ...result });
                acknowledgements.delete(correlationId);
            } catch (error) { onError(error); }
        }
    };
    const drain = () => {
        if (draining || !active() || !canApply() || !getSession()?.contentId) return draining;
        draining = (async () => {
            await acknowledge();
            await heartbeat();
            if (!active() || !canApply()) return;
            const contentId = getSession()?.contentId;
            if (!contentId) return;
            // Claim one command at a time so navigation cannot abandon a batch.
            const commands = await pullPending({ maxItems: 1, contentId });
            for (const command of commands || []) {
                const correlationId = command.correlationId;
                if (!correlationId) throw new Error('Command has no correlation identifier.');
                let result = completed.get(correlationId);
                if (!result) {
                    try {
                        if (!active() || getSession()?.contentId !== contentId || !canApply()) {
                            throw new Error('Editor changed or became busy after the command was claimed. Please retry.');
                        }
                        const payload = typeof command.payload === 'string' ? JSON.parse(command.payload) : command.payload;
                        await applyCommand({ ...command, payload }, contentId);
                        result = { status: 'APPLIED', message: 'Content updated in the CMS editor.' };
                    } catch (error) {
                        result = { status: 'FAILED', message: String(error?.body?.message || error?.message || error).slice(0, 255) };
                        onError(error);
                    }
                    completed.set(correlationId, result);
                }
                acknowledgements.set(correlationId, result);
                await acknowledge();
                await heartbeat();
            }
        })().catch(onError).finally(() => { draining = null; });
        return draining;
    };
    const pollTimer = setInterval(drain, 4000);
    const heartbeatTimer = setInterval(heartbeat, 15000);
    const onVisible = () => { if (active()) { heartbeat(); drain(); } };
    document.addEventListener('visibilitychange', onVisible);
    Promise.resolve().then(() => subscribe(drain)).then((value) => {
        if (stopped) unsubscribe(value).catch(onError);
        else subscription = value;
    }).catch(onError); // Polling works when empApi is unavailable in this editor.
    heartbeat();
    drain();
    return {
        heartbeat,
        drain,
        async stop() {
            stopped = true;
            clearInterval(pollTimer);
            clearInterval(heartbeatTimer);
            document.removeEventListener('visibilitychange', onVisible);
            await unsubscribe(subscription).catch(onError);
            await draining;
            await saving;
            await acknowledge();
            // The prescribed API owns one session per user, without a tab token.
            // Closing an older window can clear a newer window's session until
            // its next heartbeat; disconnect must still close our open session.
            if (ownedSession) await closeSession().catch(onError);
        }
    };
}