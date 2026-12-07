import { LightningElement, api, wire } from 'lwc';
import { getFieldValue, getRecord } from 'lightning/uiRecordApi';
import NAME_FIELD from '@salesforce/schema/CO_Brands__c.Name';
import STATUS_FIELD from '@salesforce/schema/CO_Brands__c.C_Status__c';
import DESCRIPTION_FIELD from '@salesforce/schema/CO_Brands__c.C_Description__c';
import PRIMARY_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_Primary_Color__c';
import SECONDARY_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_Secondary_Color__c';
import BACKGROUND_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_Background_Color__c';
import GENERAL_BACKGROUND_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_General_Background_Color__c';
import TEXT_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_Text_Color__c';
import LINK_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_Link_Color__c';
import LOGO_URL_FIELD from '@salesforce/schema/CO_Brands__c.C_Logo_Url__c';
import LOGO_ALT_TEXT_FIELD from '@salesforce/schema/CO_Brands__c.C_Logo_Alt_Text__c';
import HEADING_FONT_FIELD from '@salesforce/schema/CO_Brands__c.C_Heading_Font_Family__c';
import BODY_FONT_FIELD from '@salesforce/schema/CO_Brands__c.C_Body_Font_Family__c';
import H1_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_H1_Color__c';
import H1_FONT_SIZE_FIELD from '@salesforce/schema/CO_Brands__c.C_H1_Font_Size__c';
import BODY_FONT_SIZE_FIELD from '@salesforce/schema/CO_Brands__c.C_Body_Font_Size__c';
import CTA_BUTTON_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_CTA_Button_Color__c';
import CTA_BUTTON_TEXT_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_CTA_Button_Text_Color__c';
import CTA_BORDER_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_CTA_Border_Color__c';
import CTA_BORDER_WIDTH_FIELD from '@salesforce/schema/CO_Brands__c.C_CTA_Border_Width__c';
import CTA_BORDER_RADIUS_FIELD from '@salesforce/schema/CO_Brands__c.C_CTA_Border_Radius__c';
import CTA_FONT_SIZE_FIELD from '@salesforce/schema/CO_Brands__c.C_CTA_Font_Size__c';
import SECONDARY_CTA_BUTTON_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_Secondary_CTA_Button_Color__c';
import SECONDARY_CTA_BUTTON_TEXT_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_Secondary_CTA_Button_Text_Color__c';
import SECONDARY_CTA_BORDER_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_Secondary_CTA_Border_Color__c';
import SECONDARY_CTA_BORDER_WIDTH_FIELD from '@salesforce/schema/CO_Brands__c.C_Secondary_CTA_Border_Width__c';
import SECONDARY_CTA_BORDER_RADIUS_FIELD from '@salesforce/schema/CO_Brands__c.C_Secondary_CTA_Border_Radius__c';
import SECONDARY_CTA_FONT_SIZE_FIELD from '@salesforce/schema/CO_Brands__c.C_Secondary_CTA_Font_Size__c';
import TERTIARY_CTA_BUTTON_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_Tertiary_CTA_Button_Color__c';
import TERTIARY_CTA_BUTTON_TEXT_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_Tertiary_CTA_Button_Text_Color__c';
import TERTIARY_CTA_BORDER_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_Tertiary_CTA_Border_Color__c';
import TERTIARY_CTA_BORDER_WIDTH_FIELD from '@salesforce/schema/CO_Brands__c.C_Tertiary_CTA_Border_Width__c';
import TERTIARY_CTA_BORDER_RADIUS_FIELD from '@salesforce/schema/CO_Brands__c.C_Tertiary_CTA_Border_Radius__c';
import TERTIARY_CTA_FONT_SIZE_FIELD from '@salesforce/schema/CO_Brands__c.C_Tertiary_CTA_Font_Size__c';
import LABEL_TEXT_COLOR_FIELD from '@salesforce/schema/CO_Brands__c.C_Label_Text_Color__c';
import LABEL_FONT_SIZE_FIELD from '@salesforce/schema/CO_Brands__c.C_Label_Font_Size__c';

const FIELDS = [
    NAME_FIELD,
    STATUS_FIELD,
    DESCRIPTION_FIELD,
    PRIMARY_COLOR_FIELD,
    SECONDARY_COLOR_FIELD,
    BACKGROUND_COLOR_FIELD,
    GENERAL_BACKGROUND_COLOR_FIELD,
    TEXT_COLOR_FIELD,
    LINK_COLOR_FIELD,
    LOGO_URL_FIELD,
    LOGO_ALT_TEXT_FIELD,
    HEADING_FONT_FIELD,
    BODY_FONT_FIELD,
    H1_COLOR_FIELD,
    H1_FONT_SIZE_FIELD,
    BODY_FONT_SIZE_FIELD,
    CTA_BUTTON_COLOR_FIELD,
    CTA_BUTTON_TEXT_COLOR_FIELD,
    CTA_BORDER_COLOR_FIELD,
    CTA_BORDER_WIDTH_FIELD,
    CTA_BORDER_RADIUS_FIELD,
    CTA_FONT_SIZE_FIELD,
    SECONDARY_CTA_BUTTON_COLOR_FIELD,
    SECONDARY_CTA_BUTTON_TEXT_COLOR_FIELD,
    SECONDARY_CTA_BORDER_COLOR_FIELD,
    SECONDARY_CTA_BORDER_WIDTH_FIELD,
    SECONDARY_CTA_BORDER_RADIUS_FIELD,
    SECONDARY_CTA_FONT_SIZE_FIELD,
    TERTIARY_CTA_BUTTON_COLOR_FIELD,
    TERTIARY_CTA_BUTTON_TEXT_COLOR_FIELD,
    TERTIARY_CTA_BORDER_COLOR_FIELD,
    TERTIARY_CTA_BORDER_WIDTH_FIELD,
    TERTIARY_CTA_BORDER_RADIUS_FIELD,
    TERTIARY_CTA_FONT_SIZE_FIELD,
    LABEL_TEXT_COLOR_FIELD,
    LABEL_FONT_SIZE_FIELD
];

const PREVIEW_HEADING_SCALE = 1.2;
const PREVIEW_BODY_SCALE = 1.12;
const PREVIEW_BUTTON_SCALE = 1.08;

export default class BrandRecordPreview extends LightningElement {
    @api recordId;
    record;
    errorMessage = '';

    @wire(getRecord, { recordId: '$recordId', fields: FIELDS })
    wiredBrand({ data, error }) {
        this.record = data;
        this.errorMessage = error ? this.errorText(error) : '';
    }

    get isLoading() {
        return !this.record && !this.errorMessage;
    }

    get hasBrand() {
        return Boolean(this.record);
    }

    get brandName() {
        return this.value(NAME_FIELD, 'Brand');
    }

    get statusLabel() {
        return this.value(STATUS_FIELD, 'Draft');
    }

    get description() {
        return this.value(DESCRIPTION_FIELD, 'Reusable brand styling for Content Generator blocks.');
    }

    get logoUrl() {
        return this.value(LOGO_URL_FIELD, '');
    }

    get logoAltText() {
        return this.value(LOGO_ALT_TEXT_FIELD, `${this.brandName} logo`);
    }

    get canvasStyle() {
        return this.styleString({
            background: this.value(GENERAL_BACKGROUND_COLOR_FIELD, '#f3f6f9'),
            color: this.value(TEXT_COLOR_FIELD, '#1f2933'),
            'font-family': this.value(BODY_FONT_FIELD, 'Arial, Helvetica, sans-serif')
        });
    }

    get cardStyle() {
        return this.styleString({
            background: this.value(BACKGROUND_COLOR_FIELD, '#ffffff'),
            color: this.value(TEXT_COLOR_FIELD, '#1f2933')
        });
    }

    get eyebrowStyle() {
        return this.styleString({
            color: this.value(LINK_COLOR_FIELD, this.value(PRIMARY_COLOR_FIELD, '#215ca0'))
        });
    }

    get headingStyle() {
        return this.styleString({
            color: this.value(H1_COLOR_FIELD, this.value(PRIMARY_COLOR_FIELD, '#215ca0')),
            'font-family': this.value(HEADING_FONT_FIELD, this.value(BODY_FONT_FIELD, 'Arial, Helvetica, sans-serif')),
            'font-size': this.scaledFontSize(this.value(H1_FONT_SIZE_FIELD, '32px'), PREVIEW_HEADING_SCALE)
        });
    }

    get bodyStyle() {
        return this.styleString({
            color: this.value(TEXT_COLOR_FIELD, '#1f2933'),
            'font-size': this.scaledFontSize(this.value(BODY_FONT_SIZE_FIELD, '16px'), PREVIEW_BODY_SCALE)
        });
    }

    get primaryButtonStyle() {
        return this.buttonStyle({
            background: this.value(CTA_BUTTON_COLOR_FIELD, this.value(PRIMARY_COLOR_FIELD, '#215ca0')),
            color: this.value(CTA_BUTTON_TEXT_COLOR_FIELD, '#ffffff'),
            borderColor: this.value(CTA_BORDER_COLOR_FIELD, this.value(PRIMARY_COLOR_FIELD, '#215ca0')),
            borderWidth: this.value(CTA_BORDER_WIDTH_FIELD, '0px'),
            borderRadius: this.value(CTA_BORDER_RADIUS_FIELD, '4px'),
            fontSize: this.scaledFontSize(this.value(CTA_FONT_SIZE_FIELD, this.value(BODY_FONT_SIZE_FIELD, '16px')), PREVIEW_BUTTON_SCALE)
        });
    }

    get secondaryButtonStyle() {
        return this.buttonStyle({
            background: this.value(SECONDARY_CTA_BUTTON_COLOR_FIELD, '#ffffff'),
            color: this.value(SECONDARY_CTA_BUTTON_TEXT_COLOR_FIELD, this.value(PRIMARY_COLOR_FIELD, '#215ca0')),
            borderColor: this.value(SECONDARY_CTA_BORDER_COLOR_FIELD, this.value(PRIMARY_COLOR_FIELD, '#215ca0')),
            borderWidth: this.value(SECONDARY_CTA_BORDER_WIDTH_FIELD, '1px'),
            borderRadius: this.value(SECONDARY_CTA_BORDER_RADIUS_FIELD, this.value(CTA_BORDER_RADIUS_FIELD, '4px')),
            fontSize: this.scaledFontSize(this.value(SECONDARY_CTA_FONT_SIZE_FIELD, this.value(CTA_FONT_SIZE_FIELD, '16px')), PREVIEW_BUTTON_SCALE)
        });
    }

    get tertiaryButtonStyle() {
        return this.buttonStyle({
            background: this.value(TERTIARY_CTA_BUTTON_COLOR_FIELD, '#ffffff'),
            color: this.value(TERTIARY_CTA_BUTTON_TEXT_COLOR_FIELD, this.value(LINK_COLOR_FIELD, this.value(PRIMARY_COLOR_FIELD, '#215ca0'))),
            borderColor: this.value(TERTIARY_CTA_BORDER_COLOR_FIELD, '#ffffff'),
            borderWidth: this.value(TERTIARY_CTA_BORDER_WIDTH_FIELD, '0px'),
            borderRadius: this.value(TERTIARY_CTA_BORDER_RADIUS_FIELD, this.value(CTA_BORDER_RADIUS_FIELD, '4px')),
            fontSize: this.scaledFontSize(this.value(TERTIARY_CTA_FONT_SIZE_FIELD, this.value(CTA_FONT_SIZE_FIELD, '16px')), PREVIEW_BUTTON_SCALE)
        });
    }

    get labelLinkStyle() {
        return this.styleString({
            color: this.value(LABEL_TEXT_COLOR_FIELD, this.value(LINK_COLOR_FIELD, this.value(PRIMARY_COLOR_FIELD, '#215ca0'))),
            'font-size': this.scaledFontSize(this.value(LABEL_FONT_SIZE_FIELD, this.value(BODY_FONT_SIZE_FIELD, '16px')), PREVIEW_BUTTON_SCALE),
            'text-decoration': 'underline'
        });
    }

    get swatches() {
        return [
            this.swatch('Primary', this.value(PRIMARY_COLOR_FIELD, '#215ca0')),
            this.swatch('Secondary', this.value(SECONDARY_COLOR_FIELD, '#00a1e0')),
            this.swatch('Background', this.value(BACKGROUND_COLOR_FIELD, '#ffffff')),
            this.swatch('Text', this.value(TEXT_COLOR_FIELD, '#1f2933')),
            this.swatch('Link', this.value(LINK_COLOR_FIELD, '#215ca0'))
        ];
    }

    value(field, fallback) {
        return this.record ? getFieldValue(this.record, field) || fallback : fallback;
    }

    swatch(label, value) {
        return {
            label,
            value,
            style: this.styleString({ background: value || 'transparent' })
        };
    }

    buttonStyle(values) {
        return this.styleString({
            background: values.background,
            color: values.color,
            border: `${values.borderWidth} solid ${values.borderColor}`,
            'border-radius': values.borderRadius,
            'font-size': values.fontSize
        });
    }

    scaledFontSize(value, scale) {
        const size = String(value || '').trim();
        const match = size.match(/^(\d*\.?\d+)(px|rem|em)$/i);
        if (!match) {
            return size;
        }
        const scaledValue = Number(match[1]) * scale;
        return `${Number(scaledValue.toFixed(2))}${match[2]}`;
    }

    styleString(styles) {
        return Object.entries(styles)
            .filter(([, value]) => value !== undefined && value !== null && value !== '')
            .map(([key, value]) => `${key}:${value}`)
            .join(';');
    }

    preventNavigation(event) {
        event.preventDefault();
    }

    errorText(error) {
        return error?.body?.message || error?.message || 'The brand preview could not be loaded.';
    }
}