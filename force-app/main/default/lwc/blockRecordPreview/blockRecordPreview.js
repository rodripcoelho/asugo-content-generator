import { LightningElement, api, wire } from 'lwc';
import { getFieldValue, getRecord } from 'lightning/uiRecordApi';
import getDefaultBrandKey from '@salesforce/apex/AsUgoContentGeneratorController.getDefaultBrandKey';
import renderAdminPreview from '@salesforce/apex/AsUgoContentGeneratorController.renderAdminPreview';
import NAME_FIELD from '@salesforce/schema/CO_Blocks__c.Name';
import BLOCK_KEY_FIELD from '@salesforce/schema/CO_Blocks__c.T_Block_Key__c';
import STATUS_FIELD from '@salesforce/schema/CO_Blocks__c.C_Status__c';
import CHANNEL_FIELD from '@salesforce/schema/CO_Blocks__c.C_Channel_Availability__c';
import DEFAULT_VALUES_FIELD from '@salesforce/schema/CO_Blocks__c.T_Default_Values_JSON__c';
import FIELD_DEFINITIONS_FIELD from '@salesforce/schema/CO_Blocks__c.T_Field_Definitions_JSON__c';

const FIELDS = [
    NAME_FIELD,
    BLOCK_KEY_FIELD,
    STATUS_FIELD,
    CHANNEL_FIELD,
    DEFAULT_VALUES_FIELD,
    FIELD_DEFINITIONS_FIELD
];

export default class BlockRecordPreview extends LightningElement {
    @api recordId;
    block;
    brandKey;
    channel = 'Email';
    errorMessage = '';
    warningsText = '';
    renderedHtml = '';
    fieldRows = [];
    isRendering = false;
    lastRenderKey = '';

    connectedCallback() {
        this.loadDefaultBrand();
    }

    @wire(getRecord, { recordId: '$recordId', fields: FIELDS })
    wiredBlock({ data, error }) {
        this.block = data;
        this.errorMessage = error ? this.errorText(error) : '';
        if (data) {
            this.channel = this.firstAllowedChannel;
            this.renderPreview();
        }
    }

    renderedCallback() {
        const target = this.template.querySelector('.rendered-block');
        if (target && target.innerHTML !== this.renderedHtml) {
            target.innerHTML = this.renderedHtml || '';
        }
    }

    get isLoading() {
        return (!this.block && !this.errorMessage) || this.isRendering;
    }

    get hasBlock() {
        return Boolean(this.block);
    }

    get hasFields() {
        return this.fieldRows.length > 0;
    }

    get firstAllowedChannel() {
        const availability = this.value(CHANNEL_FIELD, 'Email');
        return availability === 'Landing' ? 'Landing' : 'Email';
    }

    get channelOptions() {
        const availability = this.value(CHANNEL_FIELD, 'Email');
        if (availability === 'Both') {
            return [
                { label: 'Email', value: 'Email' },
                { label: 'Landing', value: 'Landing' }
            ];
        }
        return [{ label: availability === 'Landing' ? 'Landing' : 'Email', value: availability === 'Landing' ? 'Landing' : 'Email' }];
    }

    get frameClass() {
        return this.channel === 'Landing' ? 'preview-frame preview-frame_landing' : 'preview-frame preview-frame_email';
    }

    async loadDefaultBrand() {
        try {
            this.brandKey = await getDefaultBrandKey();
            this.renderPreview();
        } catch (error) {
            this.errorMessage = this.errorText(error);
        }
    }

    handleChannelChange(event) {
        this.channel = event.detail.value;
        this.renderPreview();
    }

    refreshPreview() {
        this.lastRenderKey = '';
        this.renderPreview();
    }

    async renderPreview() {
        if (!this.block || !this.brandKey || this.isRendering) {
            return;
        }
        const blockKey = this.value(BLOCK_KEY_FIELD, '');
        if (!blockKey) {
            this.errorMessage = 'Block Key is required.';
            return;
        }

        const definitions = this.parseFieldDefinitions();
        const values = this.buildSampleValues(definitions);
        this.fieldRows = definitions.map((field) => this.toFieldRow(field, values[field.fieldKey]));

        const renderKey = JSON.stringify({ blockKey, brandKey: this.brandKey, channel: this.channel, values });
        if (renderKey === this.lastRenderKey) {
            return;
        }
        this.lastRenderKey = renderKey;
        this.isRendering = true;
        this.errorMessage = '';
        this.warningsText = '';
        try {
            const response = await renderAdminPreview({
                requestJson: JSON.stringify({
                    brandKey: this.brandKey,
                    blockKey,
                    channel: this.channel,
                    fieldsJson: JSON.stringify(values),
                    source: 'Block Record Preview',
                    persist: false
                })
            });
            const errors = response?.errors || [];
            const warnings = response?.warnings || [];
            this.renderedHtml = errors.length ? '' : response?.previewHtml || response?.generatedHtml || '';
            this.errorMessage = errors.map((item) => item.message).join(' ');
            this.warningsText = warnings.map((item) => item.message).join(' ');
        } catch (error) {
            this.renderedHtml = '';
            this.errorMessage = this.errorText(error);
        } finally {
            this.isRendering = false;
        }
    }

    parseFieldDefinitions() {
        const parsed = this.parseJson(this.value(FIELD_DEFINITIONS_FIELD, '[]'), []);
        if (!Array.isArray(parsed)) {
            return [];
        }
        return parsed
            .filter((field) => field && field.active !== false)
            .map((field) => ({
                fieldKey: field.fieldKey || field.key || field.T_Field_Key__c,
                label: field.label || field.C_Label__c || field.fieldKey || field.key,
                fieldType: field.fieldType || field.type || field.C_Field_Type__c || 'Text',
                defaultValue: field.defaultValue || field.C_Default_Value__c,
                placeholder: field.placeholder || field.C_Placeholder__c,
                picklistValues: field.picklistValues || field.picklistValuesJson || field.T_Picklist_Values_JSON__c,
                required: field.required === true || field.C_Is_Required__c === true,
                sortOrder: Number(field.sortOrder || field.C_Sort_Order__c || 999999)
            }))
            .filter((field) => field.fieldKey)
            .sort((left, right) => left.sortOrder - right.sortOrder);
    }

    buildSampleValues(fields) {
        const defaults = this.parseJson(this.value(DEFAULT_VALUES_FIELD, '{}'), {});
        const values = { ...(defaults && !Array.isArray(defaults) ? defaults : {}) };
        fields.forEach((field) => {
            if (values[field.fieldKey] === undefined) {
                values[field.fieldKey] = this.sampleFieldValue(field);
            }
        });
        return values;
    }

    toFieldRow(field, value) {
        const type = field.fieldType;
        const options = this.picklistOptions(field.picklistValues);
        const normalizedValue = value === undefined || value === null ? '' : String(value);
        return {
            key: field.fieldKey,
            label: `${field.label || field.fieldKey}${field.required ? ' *' : ''}`,
            value: normalizedValue,
            checked: value === true || normalizedValue.toLowerCase() === 'true',
            inputType: this.inputType(type),
            options,
            isCheckbox: type === 'Boolean' || type === 'Checkbox',
            isCombobox: options.length > 0,
            isTextarea: type === 'Textarea',
            isFormattedRichText: type === 'RichText',
            isInput: type !== 'Boolean' && type !== 'Checkbox' && type !== 'Textarea' && type !== 'RichText' && options.length === 0
        };
    }

    picklistOptions(value) {
        const parsed = this.parseJson(value, null);
        let items = [];
        if (Array.isArray(parsed)) {
            items = parsed;
        } else if (typeof value === 'string') {
            items = value.split(';');
        }
        return items
            .map((item) => (typeof item === 'string' ? { label: item.trim(), value: item.trim() } : { label: item.label || item.value, value: item.value || item.label }))
            .filter((item) => item.label && item.value);
    }

    inputType(type) {
        if (type === 'Url' || type === 'ImageUrl' || type === 'VideoUrl') {
            return 'url';
        }
        if (type === 'Number') {
            return 'number';
        }
        if (type === 'Color') {
            return 'color';
        }
        return 'text';
    }

    sampleFieldValue(field) {
        if (field.defaultValue) {
            return field.defaultValue;
        }
        const key = String(field.fieldKey || '').toLowerCase();
        const label = String(field.label || '').toLowerCase();
        const type = field.fieldType;
        if (type === 'Url') return 'https://example.com/landing-page';
        if (type === 'ImageUrl') return key.includes('icon') ? '/resource/asugo_Icon_Placeholder' : '/resource/asugo_Large_Image_Placeholder';
        if (type === 'VideoUrl') return '/resource/asugo_Video_Placeholder';
        if (type === 'NavigationElements') return '[{"label":"Overview","url":"https://example.com/overview"},{"label":"Contact","url":"https://example.com/contact"}]';
        if (type === 'RichText') return '<p>Lorem ipsum dolor sit amet, consectetur adipiscing elit.</p>';
        if (type === 'Textarea') return 'Lorem ipsum dolor sit amet, consectetur adipiscing elit.';
        if (type === 'Boolean' || type === 'Checkbox') return true;
        if (type === 'Number') return '1';
        if (type === 'Color') return '#215ca0';
        if (key.includes('cta') || key.includes('button') || label.includes('cta') || label.includes('button')) return 'Register now';
        if (key.includes('url') || key.includes('link') || label.includes('url') || label.includes('link')) return 'https://example.com/landing-page';
        if (key.includes('title') || key.includes('headline') || label.includes('title') || label.includes('headline')) return 'Lorem ipsum dolor sit amet';
        if (key.includes('subtitle') || key.includes('subheadline') || label.includes('subtitle') || label.includes('subheadline')) return 'A clear supporting message for this content block.';
        if (key.includes('alt') || label.includes('alt')) return 'Preview image';
        return field.placeholder || field.label || field.fieldKey || 'Sample text';
    }

    value(field, fallback) {
        return this.block ? getFieldValue(this.block, field) || fallback : fallback;
    }

    parseJson(value, fallback) {
        if (!value) {
            return fallback;
        }
        try {
            return JSON.parse(value);
        } catch (error) {
            return fallback;
        }
    }

    errorText(error) {
        return error?.body?.message || error?.message || 'The block preview could not be rendered.';
    }
}