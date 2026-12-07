import { LightningElement, api } from "lwc";

const SUBJECT_MAX_LENGTH = 50;
const PREHEADER_MAX_LENGTH = 100;
const PREFERENCE_CENTER_URL_ALIAS =
    "preference-center-preference-page-MCMOLYK5YGI5F2HPWFF6NTTUXYRA";

export default class ContentCheckTab extends LightningElement {
    @api previewData;

    get hasPreviewData() {
        return this.previewData != null;
    }

    get subject() {
        return this.previewData?.emailSubject?.trim() || "";
    }

    get preheader() {
        return this.previewData?.emailPreheader?.trim() || "";
    }

    get content() {
        return this.previewData?.content || "";
    }

    get subjectDisplay() {
        return this.subject || "Not provided";
    }

    get preheaderDisplay() {
        return this.preheader || "Not provided";
    }

    get subjectLength() {
        return Array.from(this.subject).length;
    }

    get preheaderLength() {
        return Array.from(this.preheader).length;
    }

    get isSubjectValid() {
        return (
            this.subjectLength > 0 &&
            this.subjectLength <= SUBJECT_MAX_LENGTH
        );
    }

    get isPreheaderValid() {
        return (
            this.preheaderLength > 0 &&
            this.preheaderLength <= PREHEADER_MAX_LENGTH
        );
    }

    get hasPreferenceCenter() {
        return this.content
            .toLowerCase()
            .includes(PREFERENCE_CENTER_URL_ALIAS.toLowerCase());
    }

    get subjectStatus() {
        if (this.subjectLength === 0) {
            return "The subject is required.";
        }

        if (this.subjectLength > SUBJECT_MAX_LENGTH) {
            return `The subject exceeds ${SUBJECT_MAX_LENGTH} characters.`;
        }

        return "Looks good.";
    }

    get preheaderStatus() {
        if (this.preheaderLength === 0) {
            return "The preheader is required.";
        }

        if (this.preheaderLength > PREHEADER_MAX_LENGTH) {
            return `The preheader exceeds ${PREHEADER_MAX_LENGTH} characters.`;
        }

        return "Looks good.";
    }

    get preferenceCenterStatus() {
        return this.hasPreferenceCenter
            ? "A Preference Center link was found."
            : "No Preference Center link was found.";
    }

    get isAllValid() {
        return (
            this.isSubjectValid &&
            this.isPreheaderValid &&
            this.hasPreferenceCenter
        );
    }

    get overallStatus() {
        return this.isAllValid ? "PASS" : "Needs Revision";
    }

    get subjectStatusClass() {
        return this.isSubjectValid
            ? "slds-text-color_success"
            : "slds-text-color_error";
    }

    get preheaderStatusClass() {
        return this.isPreheaderValid
            ? "slds-text-color_success"
            : "slds-text-color_error";
    }

    get preferenceCenterStatusClass() {
        return this.hasPreferenceCenter
            ? "slds-text-color_success"
            : "slds-text-color_error";
    }

    get overallStatusClass() {
        return this.isAllValid
            ? "slds-text-heading_medium slds-text-color_success"
            : "slds-text-heading_medium slds-text-color_error";
    }
}