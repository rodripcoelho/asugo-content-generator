import { api, LightningElement, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import { getContent, getContext, updateContent } from 'experience/cmsEditorApi';
import { getCurrentSelectedBlock } from 'experience/blockBuilderApi';
import listBrands from '@salesforce/apex/AsUgoContentGeneratorController.listBrands';
import getDefaultBrandKey from '@salesforce/apex/AsUgoContentGeneratorController.getDefaultBrandKey';
import listSections from '@salesforce/apex/AsUgoContentGeneratorController.listSections';
import getSectionDetail from '@salesforce/apex/AsUgoContentGeneratorController.getSectionDetail';
import generateContent from '@salesforce/apex/AsUgoContentGeneratorController.generateContent';
import listTrustedSiteUrls from '@salesforce/apex/AsUgoContentGeneratorController.listTrustedSiteUrls';
import compassIcon from '@salesforce/resourceUrl/asugo_Compass_Icon';
import { createBridge } from 'c/aci_emailCompanionBridge';

const DIRECTIVE_FIELDS = {
    connect: 'isApplicableToConnectSrc',
    font: 'isApplicableToFontSrc',
    frame: 'isApplicableToFrameSrc',
    img: 'isApplicableToImgSrc',
    media: 'isApplicableToMediaSrc',
    style: 'isApplicableToStyleSrc'
};

const DIRECTIVE_LABELS = {
    connect: 'connect-src (scripts)',
    font: 'font-src (fonts)',
    frame: 'frame-src (iframe content)',
    img: 'img-src (images)',
    media: 'media-src (audio and video)',
    style: 'style-src (stylesheets)'
};

const MAX_CONTENT_SCAN_DEPTH = 30;
const HIDDEN_MARKER_STYLE = 'display:none!important;mso-hide:all;font-size:0;line-height:0;max-height:0;overflow:hidden;';

export default class CmsContentGenerator extends LightningElement {
    @api layoutMode = 'standard';
    @api dockMode = 'right';

    editorMode = 'ADD';
    channel = 'Email';
    brandKey;
    sectionKey;
    brands = [];
    sections = [];
    sectionDetail;
    fieldValues = {};
    generatedBlocks = [];
    selectedGeneratedBlockId;
    selectedGeneratedBlock;
    blockInstanceName = '';
    errorMessage = '';
    trustedUrlWarning = '';
    trustedUrlOrigin = '';
    contentBody;
    nodeCounter = 0;
    isBusy = false;
    trustedSiteUrls = [];
    trustedSitesLoaded = false;
    warnedExternalUrls = new Set();
    blockSearchTerm = '';
    generatedBlockMenuOpen = false;
    dockedContainer;
    dockApplied = false;
    selectedCanvasBlockId;
    selectedCanvasOwnerNodeId;
    selectedCanvasSelectedFullHtml;
    componentBackgroundColor = '';
    wiredContentResult;
    companionBridge;
    companionContext;
    companionContextLogged = false;
    companionUpdating = false;

    @wire(getContent, {})
    wiredContent(result) {
        this.wiredContentResult = result;
        if (this.companionUpdating) return;
        const { data } = result;
        this.contentBody = this.resolveContentBody(data);
        this.refreshGeneratedBlocks();
        this.applyDetectedChannel(this.detectChannelFromGeneratedBlocks() || this.detectChannelFromCmsPayload(data));
        this.companionBridge?.heartbeat();
    }

    @wire(getContext)
    wiredContext({ data }) {
        this.companionContext = data;
        if (data && !this.companionContextLogged) {
            console.debug('[Email Companion] CMS context', data);
            this.companionContextLogged = true;
        }
        this.applyDetectedChannel(this.detectChannelFromCmsPayload(data));
        this.companionBridge?.heartbeat();
    }

    @wire(getCurrentSelectedBlock)
    wiredSelectedBlock({ data }) {
        Promise.resolve(this.handleCanvasBlockSelection(data))
            .then(() => this.companionBridge?.heartbeat())
            .catch((error) => this.fail('Email Companion', this.errorText(error)));
    }

    connectedCallback() {
        this.applyDetectedChannel(this.detectChannelFromText(window.location.href));
        this.loadBrands();
        this.companionBridge = createBridge({
            getSession: () => this.buildCompanionSession(),
            canApply: () => !this.isBusy && !!this.contentBody,
            applyCommand: (command, contentId) => this.applyCompanionCommand(command, contentId),
            onError: (error) => console.debug('[Email Companion]', this.errorText(error))
        });
    }

    disconnectedCallback() {
        this.companionBridge?.stop();
        this.companionBridge = null;
    }

    // Prefer a real ManagedContent id (20Y...) from the editor context or the page URL;
    // generic "id" values in the context can be layout UUIDs.
    findManagedContentId() {
        const pattern = /\b20Y[A-Za-z0-9]{12}(?:[A-Za-z0-9]{3})?\b/;
        let contextText = '';
        try {
            contextText = JSON.stringify(this.companionContext || {});
        } catch (e) {
            contextText = '';
        }
        const match = contextText.match(pattern) || String(window.location.href || '').match(pattern);
        return match ? match[0] : null;
    }

    companionContextValue(keys) {
        // Do not scan contentBody: its IDs belong to layout nodes.
        const scan = (node, key, depth = 0) => {
            if (!node || typeof node !== 'object' || depth > 5) return null;
            if (typeof node[key] === 'string' && node[key]) return node[key];
            for (const child of Object.values(node)) {
                const value = scan(child, key, depth + 1);
                if (value) return value;
            }
            return null;
        };
        for (const key of keys) {
            const value = scan(this.companionContext, key);
            if (value) return value;
        }
        return null;
    }

    buildCompanionSession() {
        const selected = this.findGeneratedBlockBySelection(this.selectedGeneratedBlockId);
        return {
            contentId: this.findManagedContentId() || this.companionContextValue(['managedContentId', 'contentId', 'contentKey', 'id']),
            contentName: this.companionContextValue(['contentName', 'title', 'name']) || '',
            channel: this.channel,
            brandKey: this.brandKey || '',
            selectedBlockId: selected?.id || null,
            placedBlocks: this.collectGeneratedBlocks(this.contentBody).map((block) => ({
                ...block.meta, blockId: block.id, label: block.label
            })),
            isOpen: true
        };
    }

    async applyCompanionCommand({ command, payload }, contentId) {
        if (this.isBusy) throw new Error('The Content Generator is busy. Please retry.');
        this.isBusy = true;
        try {
            const mutable = await this.getMutableContentBodyForUpdate();
            if (!mutable || !this.companionBridge || this.buildCompanionSession().contentId !== contentId) {
                throw new Error('The target CMS draft is no longer open.');
            }
            if (!payload?.blockId) throw new Error('Command has no block identifier.');
            if (!['ADD_BLOCK', 'UPDATE_BLOCK', 'DELETE_BLOCK'].includes(command)) throw new Error('Unsupported Email Companion command.');
            const matches = this.collectGeneratedBlocks(mutable).filter((block) => block.id === payload.blockId);
            if (matches.length > 1) throw new Error('This block ID occurs in multiple variations. Give each variation a unique block before editing.');
            const previous = matches[0];
            if (command === 'ADD_BLOCK' && previous) return;
            if (command !== 'ADD_BLOCK' && !previous) throw new Error('The target block no longer exists.');
            if (command === 'DELETE_BLOCK') {
                if (!this.replaceGeneratedBlock(mutable, payload.blockId, '', true)) throw new Error('The block could not be removed.');
                this.removeEmptyGeneratedHtmlSections(mutable);
                this.ensureEmptyPlaceholderIfNeeded(mutable);
            } else {
                if (!payload.blockKey || typeof payload.generatedHtml !== 'string') throw new Error('Incomplete rendered block payload.');
                const meta = {
                    ...(previous?.meta || {}),
                    blockId: payload.blockId, sectionKey: payload.blockKey,
                    brandKey: payload.brandKey, channel: payload.channel,
                    fields: payload.fields || {},
                    instanceName: previous?.meta?.instanceName || payload.instanceName || '',
                    backgroundColor: previous?.meta?.backgroundColor || '',
                    label: previous?.meta?.label || payload.label || payload.blockKey
                };
                const html = this.wrapGeneratedHtmlWithMeta(payload.generatedHtml, meta);
                if (command === 'UPDATE_BLOCK') {
                    if (!this.replaceGeneratedBlock(mutable, payload.blockId, html)) throw new Error('The block could not be replaced.');
                } else {
                    const anchors = this.collectGeneratedBlocks(mutable).filter((block) => block.id === payload.afterBlockId);
                    const anchor = anchors.length === 1 ? anchors[0] : null;
                    const inserted = anchor && this.replaceGeneratedBlock(mutable, anchor.id,
                        `${this.wrapGeneratedHtmlWithMeta(anchor.innerHtml, anchor.meta, false)}${html}`);
                    if (!inserted && !this.appendGeneratedHtml(mutable, html)) throw new Error('No writable CMS HTML area was found.');
                }
            }
            this.normalizeCmsNodeIds(mutable);
            if (!this.companionBridge || this.buildCompanionSession().contentId !== contentId) throw new Error('Editor changed before update.');
            this.companionUpdating = true;
            await updateContent({ contentBody: mutable });
            this.contentBody = mutable;
            this.refreshGeneratedBlocks();
            const selected = this.findGeneratedBlockBySelection(this.selectedGeneratedBlockId);
            if (selected) {
                this.selectedGeneratedBlock = selected;
                this.fieldValues = { ...(selected.meta.fields || {}) };
            }
            const verb = { ADD_BLOCK: 'added', UPDATE_BLOCK: 'updated', DELETE_BLOCK: 'deleted' }[command];
            this.dispatchEvent(new ShowToastEvent({ title: 'Email Companion', message: `Email Companion: block ${verb}`, variant: 'success' }));
        } finally {
            this.companionUpdating = false;
            this.isBusy = false;
        }
    }

    renderedCallback() {
        this.applyDocking();
    }

    get normalizedLayoutMode() {
        const mode = String(this.layoutMode || 'standard').toLowerCase();
        return ['palette', 'studio', 'inspector'].includes(mode) ? mode : 'standard';
    }

    get panelClass() {
        return `docked-panel docked-panel_${this.normalizedLayoutMode}`;
    }

    get bodyClass() {
        return `panel-body panel-body_${this.normalizedLayoutMode}`;
    }

    get controlPanelClass() {
        return `control-panel control-panel_${this.normalizedLayoutMode} control-panel_${this.normalizedLayoutMode}_${this.isEditMode ? 'edit' : 'add'}`;
    }

    get showPanelHeader() {
        return this.normalizedLayoutMode === 'standard' || this.normalizedLayoutMode === 'studio';
    }

    get normalizedDockMode() {
        const mode = String(this.dockMode || '').toLowerCase();
        return mode === 'left' || mode === 'right' ? mode : 'right';
    }

    applyDocking() {
        if (this.dockApplied || typeof window === 'undefined') {
            return;
        }
        window.requestAnimationFrame(() => {
            const container = this.findSalesforceExtensionContainer();
            if (!container) {
                return;
            }
            this.dockedContainer = container;
            this.applyDockStyles(container);
            this.dockApplied = true;
            window.setTimeout(() => this.releaseDockPositionLock(container), 900);
        });
    }

    findSalesforceExtensionContainer() {
        const ownHost = this.template.host;
        let exposedHost = ownHost;
        const root = ownHost?.getRootNode?.();
        if (root?.host && root.host !== ownHost) {
            exposedHost = root.host;
        }

        this.prepareHostForDocking(ownHost);
        if (exposedHost !== ownHost) {
            this.prepareHostForDocking(exposedHost);
        }

        let node = exposedHost?.parentElement;
        for (let depth = 0; node && depth < 12; depth += 1) {
            if (node === document.body || node === document.documentElement) {
                break;
            }
            const candidate = this.describeDockCandidate(node);
            if (candidate.isStrongMatch) {
                return node;
            }
            node = node.parentElement;
        }
        return null;
    }

    prepareHostForDocking(element) {
        try {
            element?.style?.setProperty('display', 'block', 'important');
            element?.style?.setProperty('height', '100%', 'important');
            element?.style?.setProperty('width', '100%', 'important');
        } catch (e) {
            // The Salesforce wrapper can block style access in some builder contexts.
        }
    }

    describeDockCandidate(element) {
        const rect = element.getBoundingClientRect();
        const style = window.getComputedStyle(element);
        const classText = String(element.className || '').toLowerCase();
        const role = String(element.getAttribute?.('role') || '').toLowerCase();
        const positioned = style.position === 'fixed' || style.position === 'absolute';
        const transformed = style.transform && style.transform !== 'none';
        const dialogLike = role === 'dialog' || classText.includes('modal') || classText.includes('popover') || classText.includes('panel') || classText.includes('overlay');
        const hasUsefulSize = rect.width >= 240 && rect.height >= 200;
        return {
            isStrongMatch: hasUsefulSize && (dialogLike || positioned || transformed)
        };
    }

    applyDockStyles(container) {
        const width = window.innerWidth < 700 ? 'calc(100vw - 16px)' : this.normalizedLayoutMode === 'studio' ? '640px' : '420px';
        const height = 'min(660px, calc(100vh - 16px))';
        const dockRight = this.normalizedDockMode === 'right';
        const styles = {
            position: 'fixed',
            left: dockRight ? 'auto' : '0',
            top: 'auto',
            right: dockRight ? '0' : 'auto',
            bottom: '0',
            width,
            minWidth: width,
            maxWidth: width,
            height,
            minHeight: '0',
            maxHeight: 'calc(100vh - 16px)',
            margin: '0',
            transform: 'none',
            zIndex: '9000',
            overflow: 'visible'
        };
        try {
            Object.keys(styles).forEach((key) => {
                container.style.setProperty(key, styles[key], 'important');
            });
            container.setAttribute('data-asugo-docked', this.normalizedDockMode);
        } catch (e) {
            // Best-effort only: Salesforce owns the CMS extension container.
        }
    }

    releaseDockPositionLock(container) {
        if (!container) {
            return;
        }
        const width = window.innerWidth < 700 ? 'calc(100vw - 16px)' : this.normalizedLayoutMode === 'studio' ? '640px' : '420px';
        const height = 'min(660px, calc(100vh - 16px))';
        const dockRight = this.normalizedDockMode === 'right';
        const unlockedStyles = {
            position: 'fixed',
            left: dockRight ? 'auto' : '0',
            top: 'auto',
            right: dockRight ? '0' : 'auto',
            bottom: '0',
            width,
            minWidth: width,
            maxWidth: width,
            height,
            minHeight: '0',
            maxHeight: 'calc(100vh - 16px)',
            margin: '0',
            zIndex: '9000',
            overflow: 'visible'
        };
        try {
            Object.keys(unlockedStyles).forEach((key) => {
                container.style.setProperty(key, unlockedStyles[key]);
            });
            container.style.removeProperty('transform');
            container.setAttribute('data-asugo-dock-unlocked', 'true');
        } catch (e) {
            // Best-effort only: Salesforce owns the CMS extension container.
        }
    }

    get brandOptions() {
        return this.brandPickerBrands.map((brand) => ({ label: brand.name, value: brand.brandKey }));
    }

    get brandCardItems() {
        return this.brandPickerBrands.map((brand) => ({
            ...brand,
            isSelected: brand.brandKey === this.brandKey,
            className: brand.brandKey === this.brandKey ? 'brand-card brand-card_selected' : 'brand-card',
            logoAlt: brand.logoAltText || `${brand.name || 'Brand'} logo`
        }));
    }

    get selectedBrand() {
        return this.brands.find((brand) => brand.brandKey === this.brandKey);
    }

    get selectedBrandLogoUrl() {
        return this.selectedBrand?.logoUrl;
    }

    get selectedBrandLogoAlt() {
        return this.selectedBrand?.logoAltText || `${this.selectedBrand?.name || 'Brand'} logo`;
    }

    get compassIconUrl() {
        return compassIcon;
    }

    get selectedSectionSummary() {
        return this.sections.find((section) => section.sectionKey === this.sectionKey) || this.sectionDetail?.section || null;
    }

    get brandPickerBrands() {
        if (this.sectionKey) {
            const section = this.selectedSectionSummary;
            if (!section || this.isSectionRestrictedToSelectedBrands(section)) {
                return [];
            }
        }
        return this.brands;
    }

    get hasMultipleBrands() {
        return this.brandPickerBrands.length > 1;
    }

    get showBrandRegion() {
        return this.showEditor && this.hasMultipleBrands && (this.isAddMode || !!this.sectionKey);
    }

    get showBrandCards() {
        return this.showBrandRegion && this.brandPickerBrands.length <= 3;
    }

    get showBrandDropdown() {
        return this.showBrandRegion && this.brandPickerBrands.length >= 4;
    }

    get blockItems() {
        const term = String(this.blockSearchTerm || '').trim().toLowerCase();
        return this.sections
            .filter((section) => {
                if (!term) {
                    return true;
                }
                return [section.name, section.category, section.channelAvailability]
                    .filter(Boolean)
                    .some((value) => String(value).toLowerCase().includes(term));
            })
            .map((section) => {
                const isSelected = section.sectionKey === this.sectionKey;
                return {
                    label: section.name,
                    value: section.sectionKey,
                    meta: [section.category || 'Custom', this.channelAvailabilityLabel(section.channelAvailability)].join(' - '),
                    isSelected,
                    className: isSelected ? 'block-option block-option_selected' : 'block-option'
                };
            });
    }

    get hasBlockItems() {
        return this.blockItems.length > 0;
    }

    get blockPickerMessage() {
        if (this.isBlockPickerDisabled) {
            return `No active ${String(this.channel || 'email').toLowerCase()} blocks are available for this brand.`;
        }
        return 'No blocks match this search.';
    }

    get normalizedBlockInstanceName() {
        return String(this.blockInstanceName || '').trim();
    }

    get fieldDefinitions() {
        const fields = this.sectionDetail?.fields || [];
        return fields.map((field) => ({
            ...field,
            value: this.fieldValues[field.fieldKey] ?? field.defaultValue ?? '',
            isRichText: field.fieldType === 'RichText',
            isTextarea: field.fieldType === 'Textarea',
            isNavigationElements: field.fieldType === 'NavigationElements',
            navigationRows: this.navigationRowsForField(field),
            inputType: field.fieldType === 'Url' || field.fieldType === 'ImageUrl' || field.fieldType === 'VideoUrl' ? 'url' : field.fieldType === 'Number' ? 'number' : field.fieldType === 'Color' ? 'color' : 'text'
        }));
    }

    get hasFields() {
        return this.fieldDefinitions.length > 0;
    }

    get showSelectedBlockForm() {
        return this.showEditor && !!this.sectionKey;
    }

    get defaultComponentBackgroundColor() {
        return this.selectedBrand?.backgroundColor || '#ffffff';
    }

    get componentBackgroundColorValue() {
        return this.componentBackgroundColor || this.defaultComponentBackgroundColor;
    }

    get showBlockPicker() {
        return this.isAddMode && this.showEditor;
    }

    get isActionDisabled() {
        return !this.brandKey || !this.sectionKey;
    }

    get isEditActionDisabled() {
        return this.isActionDisabled || !this.selectedGeneratedBlockId;
    }

    get isInsertDisabled() {
        return this.isActionDisabled || this.isBusy;
    }

    get isSaveDisabled() {
        return this.isEditActionDisabled || this.isBusy;
    }

    get isDeleteDisabled() {
        return this.isEditActionDisabled || this.isBusy;
    }

    get primaryActionLabel() {
        return this.isAddMode ? 'Insert' : 'Save block';
    }

    get isAddMode() {
        return this.editorMode === 'ADD';
    }

    get isEditMode() {
        return this.editorMode === 'EDIT';
    }

    get addModeVariant() {
        return this.isAddMode ? 'brand' : 'neutral';
    }

    get editModeVariant() {
        return this.isEditMode ? 'brand' : 'neutral';
    }

    get showEditor() {
        return this.isAddMode || !!this.selectedGeneratedBlockId;
    }

    get showEditEmptyState() {
        return this.isEditMode && !this.selectedGeneratedBlockId && this.generatedBlocks.length === 0;
    }

    get editEmptyMessage() {
        return this.generatedBlocks.length
            ? 'Select a generated block to edit its content.'
            : 'No generated blocks were found in this content. Insert a block first, or click Refresh after selecting content.';
    }

    get generatedBlockOptions() {
        return this.generatedBlockItems.map((item) => ({ label: item.plainLabel, value: item.value }));
    }

    get generatedBlockItems() {
        const countsById = this.generatedBlocks.reduce((counts, block) => {
            counts[block.id] = (counts[block.id] || 0) + 1;
            return counts;
        }, {});
        const seenById = {};
        return this.generatedBlocks.map((block) => {
            seenById[block.id] = (seenById[block.id] || 0) + 1;
            const variationLabel = block.variationLabel || this.findVariationLabelForPath(block.path);
            const dynamicLabel = variationLabel || (seenById[block.id] === 1 ? 'Default' : `Variation ${seenById[block.id]}`);
            const isDynamicContent = countsById[block.id] > 1;
            const baseLabel = this.buildGeneratedBlockLabel(block.id, block.meta);
            return {
                label: baseLabel,
                plainLabel: `${baseLabel}${isDynamicContent ? ` - Dynamic Content: ${dynamicLabel}` : ''}`,
                value: block.occurrenceKey,
                variationLabel: dynamicLabel,
                isDynamicContent,
                isSelected: block.occurrenceKey === this.selectedGeneratedBlockId,
                className: block.occurrenceKey === this.selectedGeneratedBlockId ? 'generated-block-option generated-block-option_selected' : 'generated-block-option'
            };
        });
    }

    get generatedBlockSelectorLabel() {
        const item = this.generatedBlockItems.find((block) => block.value === this.selectedGeneratedBlockId);
        return item?.label || 'Select a generated block';
    }

    get generatedBlockSelectorClass() {
        return this.generatedBlockMenuOpen ? 'generated-block-selector generated-block-selector_open' : 'generated-block-selector';
    }

    get showGeneratedBlockMenu() {
        return this.generatedBlockMenuOpen && !this.isGeneratedBlockPickerDisabled;
    }

    get isGeneratedBlockPickerDisabled() {
        return this.generatedBlocks.length === 0;
    }

    get selectedGeneratedBlockIsDynamicContent() {
        return this.selectedGeneratedBlock && this.generatedBlocks.filter((block) => block.id === this.selectedGeneratedBlock.id).length > 1;
    }

    get selectedGeneratedBlockVariationLabel() {
        if (!this.selectedGeneratedBlockIsDynamicContent) {
            return '';
        }
        return this.selectedGeneratedBlock?.variationLabel || this.findVariationLabelForPath(this.selectedGeneratedBlock?.path) || 'Default';
    }

    get isBlockPickerDisabled() {
        return this.sections.length === 0;
    }

    async loadBrands() {
        this.brands = await listBrands({ includeInactive: false });
        this.brandKey = await getDefaultBrandKey();
        if (!this.brandKey && this.brands.length) {
            this.brandKey = this.brands[0].brandKey;
        }
        await this.loadSections();
        await this.loadTrustedSiteUrls();
    }

    async loadSections() {
        const sections = await listSections({ channel: this.channel });
        this.sections = sections.filter((section) => this.isSectionAvailableForSelectedBrand(section));
        if (!this.sections.some((section) => section.sectionKey === this.sectionKey)) {
            this.sectionKey = null;
            this.sectionDetail = null;
            this.fieldValues = {};
        }
        if (this.sectionKey) {
            await this.loadSectionDetail();
        }
    }

    isSectionAvailableForSelectedBrand(section) {
        if (!this.isSectionRestrictedToSelectedBrands(section)) {
            return true;
        }
        if (!this.brandKey) {
            return false;
        }
        return this.selectedBrandKeysForSection(section).includes(this.brandKey);
    }

    isSectionRestrictedToSelectedBrands(section) {
        return section?.brandAvailability === 'Selected';
    }

    selectedBrandKeysForSection(section) {
        return String(section?.selectedBrandKeys || '')
            .split(';')
            .map((value) => value.trim())
            .filter(Boolean);
    }

    async loadSectionDetail() {
        if (!this.sectionKey) {
            this.sectionDetail = null;
            this.fieldValues = {};
            return;
        }
        const previousValues = { ...this.fieldValues };
        this.sectionDetail = await getSectionDetail({ sectionKey: this.sectionKey, channel: this.channel });
        this.fieldValues = {};
        (this.sectionDetail?.fields || []).forEach((field) => {
            this.fieldValues[field.fieldKey] = previousValues[field.fieldKey] ?? field.defaultValue ?? '';
        });
        if (!this.componentBackgroundColor) {
            this.componentBackgroundColor = this.defaultComponentBackgroundColor;
        }
    }

    async handleBrandChange(event) {
        this.brandKey = event.detail.value;
        await this.loadSections();
        if (!this.componentBackgroundColor) {
            this.componentBackgroundColor = this.defaultComponentBackgroundColor;
        }
        this.checkSelectedBrandUrls();
    }

    async handleBrandCardSelect(event) {
        this.brandKey = event.currentTarget.dataset.key;
        await this.loadSections();
        if (!this.componentBackgroundColor) {
            this.componentBackgroundColor = this.defaultComponentBackgroundColor;
        }
        this.checkSelectedBrandUrls();
    }

    async handleBlockSelect(event) {
        this.sectionKey = event.currentTarget.dataset.key;
        await this.loadSectionDetail();
    }

    handleBlockSearchChange(event) {
        this.blockSearchTerm = event.detail.value || '';
    }

    handleInputChange(event) {
        this.fieldValues = { ...this.fieldValues, [event.target.dataset.key]: event.detail.value };
        this.warnForFieldUrl(event.target.dataset.key, event.detail.value);
    }

    handleRichTextChange(event) {
        this.fieldValues = { ...this.fieldValues, [event.target.dataset.key]: event.detail.value };
    }

    handleNavigationChange(event) {
        const key = event.target.dataset.key;
        const index = Number(event.target.dataset.index);
        const property = event.target.dataset.navField;
        const rows = this.navigationRowsForKey(key);
        rows[index] = { ...rows[index], [property]: event.detail.value || '' };
        this.fieldValues = { ...this.fieldValues, [key]: JSON.stringify(rows) };
    }

    addNavigationRow(event) {
        const key = event.currentTarget.dataset.key;
        const rows = this.navigationRowsForKey(key);
        rows.push({ id: `nav-${Date.now()}-${rows.length}`, label: '', url: '' });
        this.fieldValues = { ...this.fieldValues, [key]: JSON.stringify(rows) };
    }

    removeNavigationRow(event) {
        const key = event.currentTarget.dataset.key;
        const index = Number(event.currentTarget.dataset.index);
        const rows = this.navigationRowsForKey(key);
        if (rows.length <= 1) {
            rows[0] = { ...(rows[0] || {}), label: '', url: '' };
        } else {
            rows.splice(index, 1);
        }
        this.fieldValues = { ...this.fieldValues, [key]: JSON.stringify(rows) };
    }

    navigationRowsForField(field) {
        return this.navigationRowsForValue(this.fieldValues[field.fieldKey] ?? field.defaultValue ?? '');
    }

    navigationRowsForKey(key) {
        const definition = (this.sectionDetail?.fields || []).find((field) => field.fieldKey === key);
        return this.navigationRowsForValue(this.fieldValues[key] ?? definition?.defaultValue ?? '');
    }

    navigationRowsForValue(value) {
        try {
            const parsed = JSON.parse(value || '[]');
            if (Array.isArray(parsed) && parsed.length) {
                return parsed.map((row, index) => ({ id: row.id || `nav-${index}`, label: row.label || '', url: row.url || '' }));
            }
        } catch (e) {
            // Legacy text values fall through to a single blank row.
        }
        return [{ id: 'nav-0', label: '', url: '' }];
    }

    handleBlockInstanceNameChange(event) {
        this.blockInstanceName = event.detail.value || '';
    }

    handleComponentBackgroundColorChange(event) {
        this.componentBackgroundColor = event.detail.value || '';
    }

    buildRequest(persist) {
        return {
            brandKey: this.brandKey,
            channel: this.channel,
            sectionKey: this.sectionKey,
            fieldsJson: JSON.stringify(this.fieldValues),
            source: 'CMS Builder',
            outputName: this.normalizedBlockInstanceName,
            persist
        };
    }

    async switchToAddMode() {
        this.editorMode = 'ADD';
        this.selectedGeneratedBlockId = null;
        this.selectedGeneratedBlock = null;
        this.sectionKey = null;
        this.sectionDetail = null;
        this.fieldValues = {};
        this.blockInstanceName = '';
        this.componentBackgroundColor = '';
        this.blockSearchTerm = '';
        this.errorMessage = '';
        this.trustedUrlWarning = '';
    }

    async switchToEditMode() {
        this.editorMode = 'EDIT';
        await this.refreshContentBodyFromCms();
        this.refreshGeneratedBlocks();
        this.selectedGeneratedBlockId = null;
        this.selectedGeneratedBlock = null;
        this.sectionKey = null;
        this.sectionDetail = null;
        this.fieldValues = {};
        this.blockInstanceName = '';
        this.componentBackgroundColor = '';
        this.blockSearchTerm = '';
        this.errorMessage = '';
        this.trustedUrlWarning = '';
    }

    async handleGeneratedBlocksRefresh() {
        await this.refreshContentBodyFromCms();
        this.refreshGeneratedBlocks();
    }

    async handleGeneratedBlockChange(event) {
        this.selectedGeneratedBlockId = event.detail.value;
        this.generatedBlockMenuOpen = false;
        await this.loadSelectedGeneratedBlock();
        this.companionBridge?.heartbeat();
    }

    handleGeneratedBlockMenuToggle() {
        if (this.isGeneratedBlockPickerDisabled) {
            return;
        }
        this.generatedBlockMenuOpen = !this.generatedBlockMenuOpen;
    }

    async handleGeneratedBlockSelect(event) {
        this.selectedGeneratedBlockId = event.currentTarget.dataset.value;
        this.generatedBlockMenuOpen = false;
        await this.loadSelectedGeneratedBlock();
        this.companionBridge?.heartbeat();
    }

    async loadSelectedGeneratedBlock() {
        const block = this.findGeneratedBlockBySelection(this.selectedGeneratedBlockId);
        if (!block) {
            this.errorMessage = 'The selected generated block was not found in this draft.';
            return;
        }
        this.selectedGeneratedBlock = block;
        const blockMeta = block.meta || {};
        const selectedSectionKey = blockMeta.sectionKey || '';
        if (!selectedSectionKey) {
            this.clearSelectedGeneratedBlockForm(
                'The selected generated block is missing Content Generator metadata. Reinsert this block, then use Edit block again.'
            );
            return;
        }
        this.channel = blockMeta.channel || this.channel || 'Email';
        this.brandKey = blockMeta.brandKey || this.brandKey;
        this.sectionKey = selectedSectionKey;
        this.blockInstanceName = blockMeta.instanceName || blockMeta.sectionName || '';
        this.componentBackgroundColor = blockMeta.backgroundColor || this.defaultComponentBackgroundColor;
        this.fieldValues = { ...(blockMeta.fields || {}) };
        await this.loadSections();
        if (!this.sectionKey) {
            this.clearSelectedGeneratedBlockForm(
                `The selected generated block uses "${selectedSectionKey}", but that block is not active or not available for this brand and channel. Check the Block record or reinsert it.`
            );
            return;
        }
        this.fieldValues = { ...(blockMeta.fields || {}) };
        this.componentBackgroundColor = blockMeta.backgroundColor || this.defaultComponentBackgroundColor;
        this.errorMessage = '';
        this.checkCurrentFieldUrls();
    }

    clearSelectedGeneratedBlockForm(message) {
        this.sectionKey = null;
        this.sectionDetail = null;
        this.fieldValues = {};
        this.blockInstanceName = '';
        this.componentBackgroundColor = '';
        this.errorMessage = message;
    }

    async handleCanvasBlockSelection(selectedBlock) {
        if (!selectedBlock) {
            this.selectedCanvasBlockId = null;
            return;
        }
        if (this.isBusy) {
            return;
        }
        const selectedGeneratedBlock = this.findGeneratedBlockInSelectedBlock(selectedBlock);
        if (!selectedGeneratedBlock) {
            this.selectedCanvasBlockId = null;
            this.selectedCanvasOwnerNodeId = null;
            this.selectedCanvasSelectedFullHtml = null;
            return;
        }
        const selectedGeneratedBlockId = selectedGeneratedBlock.id;
        this.selectedCanvasOwnerNodeId = this.findGeneratedBlockOwnerNodeId(selectedBlock, selectedGeneratedBlock);
        this.selectedCanvasSelectedFullHtml = selectedGeneratedBlock.fullHtml;
        if (
            selectedGeneratedBlock.occurrenceKey === this.selectedCanvasBlockId &&
            selectedGeneratedBlock.occurrenceKey === this.selectedGeneratedBlockId &&
            this.isEditMode
        ) {
            return;
        }
        this.selectedCanvasBlockId = selectedGeneratedBlock.occurrenceKey;
        this.refreshGeneratedBlocks();
        const matchingBlock = this.findMatchingGeneratedBlockOccurrence(selectedGeneratedBlock);
        if (!matchingBlock) {
            return;
        }
        this.editorMode = 'EDIT';
        this.selectedGeneratedBlockId = matchingBlock.occurrenceKey;
        await this.loadSelectedGeneratedBlock();
        this.companionBridge?.heartbeat();
    }

    findGeneratedBlockInSelectedBlock(selectedBlock) {
        const blocks = this.collectGeneratedBlocks(selectedBlock);
        return blocks.length === 1 ? blocks[0] : null;
    }

    findMatchingGeneratedBlockOccurrence(selectedBlock) {
        if (!selectedBlock) {
            return null;
        }
        const byExactHtml = this.generatedBlocks.find((block) => block.id === selectedBlock.id && block.fullHtml === selectedBlock.fullHtml);
        if (byExactHtml) {
            return byExactHtml;
        }
        const matches = this.generatedBlocks.filter((block) => block.id === selectedBlock.id);
        return matches.length === 1 ? matches[0] : null;
    }

    findGeneratedBlockOwnerNodeId(selectedBlock, generatedBlock) {
        if (!selectedBlock || !generatedBlock) {
            return null;
        }
        const nodePath = this.normalizeBlockNodePathFromDeepPath(generatedBlock.path);
        const ownerNode = nodePath?.length ? this.getByPath(selectedBlock, nodePath) : selectedBlock;
        return ownerNode?.id || selectedBlock.id || null;
    }

    findUpdatedGeneratedBlock(blockId) {
        if (this.selectedCanvasOwnerNodeId) {
            const nodePath = this.findNodePathById(this.contentBody, this.selectedCanvasOwnerNodeId);
            if (nodePath) {
                const ownerBlocks = this.collectGeneratedBlocks(this.getByPath(this.contentBody, nodePath));
                const block = ownerBlocks.find((item) => item.id === blockId);
                if (block) {
                    const fullPath = [...nodePath, ...block.path];
                    return {
                        ...block,
                        path: fullPath,
                        occurrenceKey: this.buildOccurrenceKey(fullPath, block.id, this.generatedBlocks.length)
                    };
                }
            }
        }
        return this.generatedBlocks.find((block) => block.id === blockId);
    }

    async insertBlock() {
        this.errorMessage = '';
        if (this.isBusy) {
            return;
        }
        this.isBusy = true;
        try {
            const response = await generateContent({ requestJson: JSON.stringify(this.buildRequest(true)) });
            if (!this.handleResponse(response)) {
                return;
            }
            const mutable = await this.getMutableContentBodyForUpdate();
            if (!mutable) {
                this.fail('Insert failed', 'Draft content is not ready.');
                return;
            }
            const blockId = this.createGeneratedBlockId();
            const wrappedHtml = this.wrapGeneratedHtml(response.generatedHtml, blockId);
            if (!this.appendGeneratedHtml(mutable, wrappedHtml)) {
                this.fail('Insert failed', 'No writable CMS HTML area was found.');
                return;
            }
            this.normalizeCmsNodeIds(mutable);
            await updateContent({ contentBody: mutable });
            this.contentBody = mutable;
            this.refreshGeneratedBlocks();
            this.dispatchEvent(new ShowToastEvent({ title: 'Inserted', message: 'Generated block inserted.', variant: 'success' }));
        } catch (error) {
            this.fail('Insert failed', this.errorText(error));
        } finally {
            this.isBusy = false;
        }
    }

    async updateSelectedBlock() {
        this.errorMessage = '';
        if (this.isBusy) {
            return;
        }
        this.isBusy = true;
        try {
            if (this.selectedGeneratedBlockIsDynamicContent && !this.isSelectedCanvasBlockCurrent()) {
                this.fail('Save failed', 'Select this exact Dynamic Content variation in the CMS editor before saving it.');
                return;
            }
            const response = await generateContent({ requestJson: JSON.stringify(this.buildRequest(true)) });
            if (!this.handleResponse(response)) {
                return;
            }
            const mutable = await this.getMutableContentBodyForUpdate();
            if (!mutable || !this.selectedGeneratedBlockId) {
                this.fail('Save failed', 'Select a generated block first.');
                return;
            }
            const replacementBlockId = this.selectedGeneratedBlock?.id || this.selectedGeneratedBlockId;
            const wrappedHtml = this.wrapGeneratedHtml(response.generatedHtml, replacementBlockId);
            if (!this.replaceGeneratedBlock(mutable, this.selectedGeneratedBlockId, wrappedHtml, false, this.selectedCanvasOwnerNodeId, this.selectedGeneratedBlock?.fullHtml)) {
                this.fail('Save failed', 'The selected generated block could not be replaced.');
                return;
            }
            this.normalizeCmsNodeIds(mutable);
            await updateContent({ contentBody: mutable });
            this.contentBody = mutable;
            this.refreshGeneratedBlocks();
            this.selectedGeneratedBlock = this.findUpdatedGeneratedBlock(replacementBlockId);
            this.selectedGeneratedBlockId = this.selectedGeneratedBlock?.occurrenceKey || this.selectedGeneratedBlockId;
            this.dispatchEvent(new ShowToastEvent({ title: 'Saved', message: 'Generated block updated.', variant: 'success' }));
        } catch (error) {
            this.fail('Save failed', this.errorText(error));
        } finally {
            this.isBusy = false;
        }
    }

    async deleteSelectedBlock() {
        this.errorMessage = '';
        if (this.isBusy) {
            return;
        }
        if (this.selectedGeneratedBlockIsDynamicContent && !this.isSelectedCanvasBlockCurrent()) {
            this.fail('Delete failed', 'Select this exact Dynamic Content variation in the CMS editor before deleting it.');
            return;
        }
        this.isBusy = true;
        try {
            const mutable = await this.getMutableContentBodyForUpdate();
            if (!mutable || !this.selectedGeneratedBlockId) {
                this.fail('Delete failed', 'Select a generated block first.');
                return;
            }
            if (!this.replaceGeneratedBlock(mutable, this.selectedGeneratedBlockId, '', true, this.selectedCanvasOwnerNodeId, this.selectedGeneratedBlock?.fullHtml)) {
                this.fail('Delete failed', 'The selected generated block could not be deleted.');
                return;
            }
            this.removeEmptyGeneratedHtmlSections(mutable);
            this.ensureEmptyPlaceholderIfNeeded(mutable);
            this.normalizeCmsNodeIds(mutable);
            await updateContent({ contentBody: mutable });
            this.contentBody = mutable;
            this.selectedGeneratedBlockId = null;
            this.selectedGeneratedBlock = null;
            this.generatedBlockMenuOpen = false;
            this.selectedCanvasBlockId = null;
            this.selectedCanvasOwnerNodeId = null;
            this.selectedCanvasSelectedFullHtml = null;
            this.sectionKey = null;
            this.sectionDetail = null;
            this.fieldValues = {};
            this.blockInstanceName = '';
            this.componentBackgroundColor = '';
            this.refreshGeneratedBlocks();
            this.dispatchEvent(new ShowToastEvent({ title: 'Deleted', message: 'Generated block deleted.', variant: 'success' }));
        } catch (error) {
            this.fail('Delete failed', this.errorText(error));
        } finally {
            this.isBusy = false;
        }
    }

    isSelectedCanvasBlockCurrent() {
        if (!this.selectedGeneratedBlock) {
            return false;
        }
        return this.selectedCanvasBlockId === this.selectedGeneratedBlock.occurrenceKey ||
            (!!this.selectedGeneratedBlock.fullHtml && this.selectedGeneratedBlock.fullHtml === this.selectedCanvasSelectedFullHtml);
    }

    handleResponse(response) {
        const errors = response?.errors || [];
        if (errors.length) {
            this.errorMessage = errors.map((item) => item.message).join(' ');
            this.dispatchEvent(new ShowToastEvent({ title: 'Validation failed', message: this.errorMessage, variant: 'error' }));
            return false;
        }
        return true;
    }

    refreshGeneratedBlocks() {
        this.generatedBlocks = this.collectGeneratedBlocks(this.contentBody);
        if (this.selectedGeneratedBlockId && !this.findGeneratedBlockBySelection(this.selectedGeneratedBlockId)) {
            this.selectedGeneratedBlockId = null;
            this.selectedGeneratedBlock = null;
        }
        this.companionBridge?.heartbeat();
    }

    async getMutableContentBodyForUpdate() {
        const latestBody = await this.refreshContentBodyFromCms();
        if (latestBody) {
            return this.clone(latestBody);
        }
        return this.clone(this.contentBody);
    }

    async refreshContentBodyFromCms() {
        try {
            if (this.wiredContentResult) {
                await refreshApex(this.wiredContentResult);
                const latestBody = this.resolveContentBody(this.wiredContentResult.data);
                if (latestBody) {
                    this.contentBody = latestBody;
                    return latestBody;
                }
            }
        } catch (e) {
            // Some CMS editor API adapters are wire-only in certain builder contexts.
        }
        return null;
    }

    async applyDetectedChannel(detectedChannel) {
        if (!detectedChannel || detectedChannel === this.channel) {
            return;
        }
        this.channel = detectedChannel;
        if (this.brands.length) {
            await this.loadSections();
        }
    }

    detectChannelFromGeneratedBlocks() {
        const block = (this.generatedBlocks || []).find((item) => item?.meta?.channel);
        return this.normalizeDetectedChannel(block?.meta?.channel);
    }

    detectChannelFromCmsPayload(payload) {
        if (!payload) {
            return null;
        }
        const focusedValue = this.findFirstContextChannelValue(payload);
        return this.normalizeDetectedChannel(focusedValue) || this.detectChannelFromText(JSON.stringify(payload || {}));
    }

    findFirstContextChannelValue(node, depth = 0) {
        if (!node || depth > 8) {
            return null;
        }
        if (Array.isArray(node)) {
            for (const item of node) {
                const found = this.findFirstContextChannelValue(item, depth + 1);
                if (found) return found;
            }
            return null;
        }
        if (typeof node === 'object') {
            for (const key of Object.keys(node)) {
                const normalizedKey = key.toLowerCase();
                const value = node[key];
                if (
                    typeof value === 'string' &&
                    (normalizedKey.includes('channel') ||
                        normalizedKey.includes('type') ||
                        normalizedKey.includes('template') ||
                        normalizedKey.includes('content') ||
                        normalizedKey.includes('format'))
                ) {
                    const detected = this.normalizeDetectedChannel(value);
                    if (detected) return detected;
                }
            }
            for (const key of Object.keys(node)) {
                const found = this.findFirstContextChannelValue(node[key], depth + 1);
                if (found) return found;
            }
        }
        return null;
    }

    detectChannelFromText(value) {
        const text = String(value || '').toLowerCase();
        if (!text) {
            return null;
        }
        if (/(landing[\s_-]*page|landingpage|cms[\s_-]*landing|web[\s_-]*page|site[\s_-]*page|\blanding\b)/i.test(text)) {
            return 'Landing';
        }
        if (/(email|e-mail|cms[\s_-]*email|mailing|message)/i.test(text)) {
            return 'Email';
        }
        return null;
    }

    normalizeDetectedChannel(value) {
        const text = String(value || '').toLowerCase();
        if (!text) {
            return null;
        }
        if (text.includes('landing') || text.includes('webpage') || text.includes('web page') || text.includes('site page')) {
            return 'Landing';
        }
        if (text.includes('email') || text.includes('e-mail') || text.includes('mailing')) {
            return 'Email';
        }
        return null;
    }

    channelAvailabilityLabel(value) {
        return value === 'Both' ? 'Email & Landing' : value || this.channel;
    }

    appendGeneratedHtml(contentBody, html) {
        if (contentBody && typeof contentBody === 'object' && !Array.isArray(contentBody)) {
            const rootKey = 'sfdc_cms:block';
            if (!contentBody[rootKey]) {
                contentBody[rootKey] = this.buildRootNode();
            }
            const root = contentBody[rootKey];
            if (root && Array.isArray(root.children)) {
                this.removeEmptyPlaceholderSections(root);
                root.children.push(this.buildSectionNode(html));
                return true;
            }
        }
        const path = this.findFirstHtmlStringPath(contentBody);
        if (path) {
            this.setByPath(contentBody, path, `${this.getByPath(contentBody, path) || ''}\n${html}`);
            return true;
        }
        return false;
    }

    wrapGeneratedHtml(html, blockId) {
        const meta = {
            blockId,
            brandKey: this.brandKey,
            sectionKey: this.sectionKey,
            channel: this.channel,
            instanceName: this.normalizedBlockInstanceName,
            backgroundColor: this.componentBackgroundColorValue,
            fields: this.fieldValues,
            label: this.buildGeneratedBlockLabel(blockId)
        };
        return this.wrapGeneratedHtmlWithMeta(html, meta);
    }

    wrapGeneratedHtmlWithMeta(html, meta, applyBackground = true) {
        const encodedMeta = this.encodeMetadata(meta);
        const background = this.sanitizeCssColor(meta.backgroundColor);
        const body = applyBackground && background
            ? `<div style="background-color:${background};">${this.applyBackgroundToOuterContainer(html, background)}</div>`
            : String(html || '');
        return `${this.buildGeneratedBlockMarker('start', meta.blockId, encodedMeta)}${body}${this.buildGeneratedBlockMarker('end', meta.blockId)}`;
    }

    buildGeneratedBlockMarker(type, blockId, encodedMeta = '') {
        const idAttribute = type === 'start' ? 'data-asugo-block-start' : 'data-asugo-block-end';
        const metadataAttribute = type === 'start' ? ` data-asugo-block-meta="${this.encodeAttribute(encodedMeta)}"` : '';
        const markerContent = type === 'start' && encodedMeta ? this.encodeHtmlEntities(encodedMeta) : '&nbsp;';
        return `<span ${idAttribute}="${this.encodeAttribute(blockId)}"${metadataAttribute} style="${HIDDEN_MARKER_STYLE}">${markerContent}</span>`;
    }

    applyComponentBackground(html) {
        const backgroundColor = this.sanitizeCssColor(this.componentBackgroundColorValue);
        const source = String(html || '');
        if (!backgroundColor) {
            return source;
        }
        const adjusted = this.applyBackgroundToOuterContainer(source, backgroundColor);
        return `<div style="background-color:${backgroundColor};">${adjusted}</div>`;
    }

    applyBackgroundToOuterContainer(html, backgroundColor) {
        const source = String(html || '');
        const openingTagPattern = /<(table|section|div)\b([^>]*)>/i;
        const match = openingTagPattern.exec(source);
        if (!match) {
            return source;
        }

        const openingTag = match[0];
        let updatedOpeningTag;
        if (/\sstyle\s*=\s*"/i.test(openingTag)) {
            updatedOpeningTag = openingTag.replace(/(\sstyle\s*=\s*"[^"]*?)(background(?:-color)?\s*:\s*)([^;"]+)/i, `$1$2${backgroundColor}`);
            if (updatedOpeningTag === openingTag) {
                updatedOpeningTag = openingTag.replace(/(\sstyle\s*=\s*")/i, `$1background-color:${backgroundColor};`);
            }
        } else if (/\sstyle\s*=\s*'/i.test(openingTag)) {
            updatedOpeningTag = openingTag.replace(/(\sstyle\s*=\s*'[^']*?)(background(?:-color)?\s*:\s*)([^;']+)/i, `$1$2${backgroundColor}`);
            if (updatedOpeningTag === openingTag) {
                updatedOpeningTag = openingTag.replace(/(\sstyle\s*=\s*')/i, `$1background-color:${backgroundColor};`);
            }
        } else {
            updatedOpeningTag = openingTag.replace(/>$/, ` style="background-color:${backgroundColor};">`);
        }
        return source.slice(0, match.index) + updatedOpeningTag + source.slice(match.index + openingTag.length);
    }

    sanitizeCssColor(value) {
        const text = String(value || '').trim();
        if (!text) {
            return '';
        }
        if (/^transparent$/i.test(text)) {
            return 'transparent';
        }
        if (/^#[0-9a-f]{3}([0-9a-f]{3})?$/i.test(text)) {
            return text;
        }
        if (/^rgba?\(\s*[\d.]+%?\s*,\s*[\d.]+%?\s*,\s*[\d.]+%?\s*(,\s*(0|1|0?\.\d+)\s*)?\)$/i.test(text)) {
            return text;
        }
        return '';
    }

    collectGeneratedBlocks(node, path = [], out = [], depth = 0) {
        if (!node || depth > MAX_CONTENT_SCAN_DEPTH) return out;
        if (typeof node === 'string') {
            this.collectMarkerGeneratedBlocksFromString(node, path, out, false);
            this.collectMarkerGeneratedBlocksFromString(node, path, out, true);

            const regex = /<!--ASUGO_BLOCK_START\s+([A-Za-z0-9+/=]+)-->([\s\S]*?)<!--ASUGO_BLOCK_END\s+([^>]+?)-->/g;
            let match;
            while ((match = regex.exec(node)) !== null) {
                const meta = this.decodeMetadata(match[1]);
                const id = meta.blockId || match[3];
                out.push({
                    id,
                    occurrenceKey: this.buildOccurrenceKey(path, id, out.length),
                    variationLabel: this.findVariationLabelForPath(path),
                    label: this.buildGeneratedBlockLabel(id, meta),
                    path: [...path],
                    innerHtml: match[2],
                    fullHtml: match[0],
                    encoded: false,
                    meta
                });
            }
            const encodedRegex = /&lt;!--ASUGO_BLOCK_START\s+([A-Za-z0-9+/=]+)--&gt;([\s\S]*?)&lt;!--ASUGO_BLOCK_END\s+([^&]+?)--&gt;/g;
            let encodedMatch;
            while ((encodedMatch = encodedRegex.exec(node)) !== null) {
                const meta = this.decodeMetadata(encodedMatch[1]);
                const id = meta.blockId || encodedMatch[3];
                out.push({
                    id,
                    occurrenceKey: this.buildOccurrenceKey(path, id, out.length),
                    variationLabel: this.findVariationLabelForPath(path),
                    label: this.buildGeneratedBlockLabel(id, meta),
                    path: [...path],
                    innerHtml: this.decodeHtmlEntities(encodedMatch[2]),
                    fullHtml: encodedMatch[0],
                    encoded: true,
                    meta
                });
            }
            return out;
        }
        if (Array.isArray(node)) {
            node.forEach((item, index) => this.collectGeneratedBlocks(item, [...path, index], out, depth + 1));
            return out;
        }
        if (typeof node === 'object') {
            Object.keys(node).forEach((key) => this.collectGeneratedBlocks(node[key], [...path, key], out, depth + 1));
        }
        return out;
    }

    collectMarkerGeneratedBlocksFromString(node, path, out, encoded) {
        const regex = encoded
            ? /&lt;span\b([\s\S]*?data-asugo-block-start[\s\S]*?)&gt;([\s\S]*?)&lt;\/span&gt;([\s\S]*?)&lt;span\b([\s\S]*?data-asugo-block-end[\s\S]*?)&gt;[\s\S]*?&lt;\/span&gt;/gi
            : /<span\b([^>]*data-asugo-block-start[^>]*)>([\s\S]*?)<\/span>([\s\S]*?)<span\b([^>]*data-asugo-block-end[^>]*)>[\s\S]*?<\/span>/gi;
        let match;
        while ((match = regex.exec(node)) !== null) {
            const startAttributes = encoded ? this.decodeHtmlEntities(match[1]) : match[1];
            const startContent = encoded ? this.decodeHtmlEntities(match[2]) : match[2];
            const innerHtml = encoded ? this.decodeHtmlEntities(match[3]) : match[3];
            const endAttributes = encoded ? this.decodeHtmlEntities(match[4]) : match[4];
            const meta = this.decodeMetadataFromMarker(startAttributes, startContent);
            const id = meta.blockId || this.attributeValue(startAttributes, 'data-asugo-block-start') || this.attributeValue(endAttributes, 'data-asugo-block-end');
            if (!id) {
                continue;
            }
            out.push({
                id,
                occurrenceKey: this.buildOccurrenceKey(path, id, out.length),
                variationLabel: this.findVariationLabelForPath(path),
                label: this.buildGeneratedBlockLabel(id, meta),
                path: [...path],
                innerHtml,
                fullHtml: match[0],
                encoded,
                meta
            });
        }
    }

    replaceGeneratedBlock(contentBody, blockId, replacement, removeEmptyOwner = false, ownerNodeId = null, selectedFullHtml = null) {
        let allBlocks = ownerNodeId
            ? this.collectGeneratedBlocksFromOwnerNode(contentBody, ownerNodeId)
            : this.collectGeneratedBlocks(contentBody);
        if (!allBlocks.length && ownerNodeId) {
            allBlocks = this.collectGeneratedBlocks(contentBody);
        }
        let blocks = allBlocks.filter((block) => block.occurrenceKey === blockId);
        if (!blocks.length && selectedFullHtml) {
            blocks = allBlocks.filter((block) => block.fullHtml === selectedFullHtml);
        }
        if (!blocks.length) {
            blocks = allBlocks.filter((block) => block.id === blockId);
        }
        for (const block of blocks) {
            const path = block.path;
            const current = this.getByPath(contentBody, path);
            const updated = this.replaceGeneratedBlockInString(current, block.id, replacement, block.fullHtml);
            if (updated !== current) {
                if (
                    removeEmptyOwner &&
                    this.isEmptyHtmlValue(updated) &&
                    (this.removeGeneratedSectionByBlockPath(contentBody, path) || this.removeOwningNodeByDeepPath(contentBody, path))
                ) {
                    return true;
                }
                this.setByPath(contentBody, path, updated);
                return true;
            }
        }
        return false;
    }

    collectGeneratedBlocksFromOwnerNode(contentBody, ownerNodeId) {
        const nodePath = this.findNodePathById(contentBody, ownerNodeId);
        if (!nodePath) {
            return [];
        }
        const node = this.getByPath(contentBody, nodePath);
        return this.collectGeneratedBlocks(node).map((block, index) => {
            const fullPath = [...nodePath, ...block.path];
            return {
                ...block,
                path: fullPath,
                occurrenceKey: this.buildOccurrenceKey(fullPath, block.id, index)
            };
        });
    }

    findGeneratedBlockBySelection(selection) {
        return this.generatedBlocks.find((block) => block.occurrenceKey === selection) || this.generatedBlocks.find((block) => block.id === selection);
    }

    isDuplicateGeneratedBlockId(blockId) {
        if (!blockId) {
            return false;
        }
        return this.generatedBlocks.filter((block) => block.id === blockId).length > 1;
    }

    buildOccurrenceKey(path, blockId, index) {
        return `${blockId}::${index}::${this.encodeMetadata({ path })}`;
    }

    findNodePathById(node, id, path = [], depth = 0) {
        if (!id || !node || depth > 18) {
            return null;
        }
        if (Array.isArray(node)) {
            for (let index = 0; index < node.length; index += 1) {
                const found = this.findNodePathById(node[index], id, [...path, index], depth + 1);
                if (found) return found;
            }
            return null;
        }
        if (typeof node === 'object') {
            if (node.id === id) {
                return path;
            }
            for (const key of Object.keys(node)) {
                const found = this.findNodePathById(node[key], id, [...path, key], depth + 1);
                if (found) return found;
            }
        }
        return null;
    }

    findVariationLabelForPath(path) {
        if (!Array.isArray(path) || !this.contentBody) {
            return '';
        }
        for (let index = path.length; index >= 0; index -= 1) {
            const node = this.getByPath(this.contentBody, path.slice(0, index));
            const label = this.extractVariationLabel(node);
            if (label) {
                return label;
            }
        }
        return '';
    }

    extractVariationLabel(node) {
        if (!node || typeof node !== 'object' || Array.isArray(node)) {
            return '';
        }
        const context = `${node.definition || ''} ${node.type || ''} ${node.componentName || ''}`.toLowerCase();
        const sources = [node, node.attributes || {}, node.properties || {}, node.metadata || {}, node.config || {}];
        for (const source of sources) {
            for (const key of Object.keys(source || {})) {
                const value = source[key];
                if (typeof value !== 'string') {
                    continue;
                }
                const normalizedKey = key.toLowerCase();
                const looksDynamic = context.includes('dynamic') ||
                    context.includes('variation') ||
                    context.includes('variant') ||
                    context.includes('personal') ||
                    normalizedKey.includes('variation') ||
                    normalizedKey.includes('variant') ||
                    normalizedKey.includes('audience') ||
                    normalizedKey.includes('decision');
                const looksLikeLabel = normalizedKey.includes('label') ||
                    normalizedKey.includes('name') ||
                    normalizedKey.includes('title') ||
                    normalizedKey.includes('audience') ||
                    normalizedKey.includes('variation') ||
                    normalizedKey.includes('variant');
                const cleanValue = value.trim();
                if (looksDynamic && looksLikeLabel && cleanValue && cleanValue.length <= 80 && !/[<>{}]/.test(cleanValue)) {
                    return cleanValue;
                }
            }
        }
        return '';
    }

    replaceGeneratedBlockInString(value, blockId, replacement, exactFullHtml = null) {
        const source = String(value || '');
        if (exactFullHtml && source.includes(exactFullHtml)) {
            const exactReplacement = exactFullHtml.includes('&lt;') ? this.encodeHtmlEntities(replacement) : replacement;
            return source.replace(exactFullHtml, exactReplacement);
        }
        const markerRegex = /<span\b([^>]*data-asugo-block-start[^>]*)>[\s\S]*?<\/span>[\s\S]*?<span\b([^>]*data-asugo-block-end[^>]*)>[\s\S]*?<\/span>/gi;
        let updated = source.replace(markerRegex, (full, startAttributes, endAttributes) => {
            const meta = this.decodeMetadata(this.attributeValue(startAttributes, 'data-asugo-block-meta'));
            const currentId = meta.blockId || this.attributeValue(startAttributes, 'data-asugo-block-start') || this.attributeValue(endAttributes, 'data-asugo-block-end');
            return currentId === blockId ? replacement : full;
        });
        if (updated !== source) {
            return updated;
        }
        const encodedMarkerRegex = /&lt;span\b([\s\S]*?data-asugo-block-start[\s\S]*?)&gt;[\s\S]*?&lt;\/span&gt;[\s\S]*?&lt;span\b([\s\S]*?data-asugo-block-end[\s\S]*?)&gt;[\s\S]*?&lt;\/span&gt;/gi;
        updated = source.replace(encodedMarkerRegex, (full, startAttributes, endAttributes) => {
            const decodedStartAttributes = this.decodeHtmlEntities(startAttributes);
            const decodedEndAttributes = this.decodeHtmlEntities(endAttributes);
            const meta = this.decodeMetadata(this.attributeValue(decodedStartAttributes, 'data-asugo-block-meta'));
            const currentId = meta.blockId || this.attributeValue(decodedStartAttributes, 'data-asugo-block-start') || this.attributeValue(decodedEndAttributes, 'data-asugo-block-end');
            return currentId === blockId ? this.encodeHtmlEntities(replacement) : full;
        });
        if (updated !== source) {
            return updated;
        }
        const regex = /<!--ASUGO_BLOCK_START\s+([A-Za-z0-9+/=]+)-->([\s\S]*?)<!--ASUGO_BLOCK_END\s+([^>]+?)-->/g;
        updated = source.replace(regex, (full, encodedMeta, innerHtml, endId) => {
            const meta = this.decodeMetadata(encodedMeta);
            const currentId = meta.blockId || endId;
            return currentId === blockId ? replacement : full;
        });
        if (updated !== source) {
            return updated;
        }
        const encodedRegex = /&lt;!--ASUGO_BLOCK_START\s+([A-Za-z0-9+/=]+)--&gt;([\s\S]*?)&lt;!--ASUGO_BLOCK_END\s+([^&]+?)--&gt;/g;
        updated = source.replace(encodedRegex, (full, encodedMeta, innerHtml, endId) => {
            const meta = this.decodeMetadata(encodedMeta);
            const currentId = meta.blockId || endId;
            return currentId === blockId ? this.encodeHtmlEntities(replacement) : full;
        });
        return updated;
    }

    removeGeneratedSectionByBlockPath(contentBody, deepPath) {
        const sectionPath = this.findNearestDefinitionPath(contentBody, deepPath, 'lightning/section');
        return sectionPath ? this.removeNodeAtPath(contentBody, sectionPath) : false;
    }

    removeEmptyGeneratedHtmlSections(contentBody) {
        const blocks = this.findEmptyHtmlBlockPaths(contentBody);
        blocks
            .sort((left, right) => right.length - left.length)
            .forEach((path) => {
                this.removeGeneratedSectionByBlockPath(contentBody, path) || this.removeOwningNodeByDeepPath(contentBody, path);
            });
    }

    findEmptyHtmlBlockPaths(node, path = [], out = [], depth = 0) {
        if (!node || depth > 18) {
            return out;
        }
        if (Array.isArray(node)) {
            node.forEach((item, index) => this.findEmptyHtmlBlockPaths(item, [...path, index], out, depth + 1));
            return out;
        }
        if (typeof node === 'object') {
            const definition = String(node.definition || '').toLowerCase();
            const rawHtml = node.attributes?.rawHtml;
            if (definition === 'lightning/html' && typeof rawHtml === 'string' && this.isEmptyHtmlValue(rawHtml)) {
                out.push([...path, 'attributes', 'rawHtml']);
                return out;
            }
            Object.keys(node).forEach((key) => this.findEmptyHtmlBlockPaths(node[key], [...path, key], out, depth + 1));
        }
        return out;
    }

    findNearestDefinitionPath(contentBody, deepPath, definitionName) {
        if (!Array.isArray(deepPath)) return null;
        const expectedDefinition = String(definitionName || '').toLowerCase();
        for (let index = deepPath.length; index >= 0; index -= 1) {
            const candidatePath = deepPath.slice(0, index);
            const node = this.getByPath(contentBody, candidatePath);
            if (node && typeof node === 'object' && !Array.isArray(node) && String(node.definition || '').toLowerCase() === expectedDefinition) {
                return candidatePath;
            }
        }
        return null;
    }

    buildGeneratedBlockLabel(blockId, meta = null) {
        const data = meta || {
            sectionKey: this.sectionKey,
            brandKey: this.brandKey
        };
        const section = this.sections.find((item) => item.sectionKey === data.sectionKey);
        const instanceName = data.instanceName || data.sectionName || (meta ? data.label : this.normalizedBlockInstanceName);
        if (instanceName) {
            return instanceName;
        }
        const sectionLabel = section?.name || data.sectionKey || 'Generated block';
        const brandLabel = data.brandKey || 'brand';
        return `${sectionLabel} - ${brandLabel} - ${String(blockId).slice(-6)}`;
    }

    createGeneratedBlockId() {
        return this.generateUuid();
    }

    encodeMetadata(meta) {
        return btoa(encodeURIComponent(JSON.stringify(meta)));
    }

    decodeMetadata(encoded) {
        try {
            return JSON.parse(decodeURIComponent(atob(encoded)));
        } catch (e) {
            return {};
        }
    }

    decodeMetadataFromMarker(startAttributes, startContent = '') {
        return this.decodeMetadata(this.attributeValue(startAttributes, 'data-asugo-block-meta') || this.markerContentValue(startContent));
    }

    markerContentValue(value) {
        const normalized = this.decodeHtmlEntities(value)
            .replace(/&nbsp;/gi, '')
            .replace(/\u00a0/g, '')
            .trim();
        return /^[A-Za-z0-9+/=]+$/.test(normalized) ? normalized : '';
    }

    encodeHtmlEntities(value) {
        return String(value || '')
            .replaceAll('&', '&amp;')
            .replaceAll('<', '&lt;')
            .replaceAll('>', '&gt;')
            .replaceAll('"', '&quot;')
            .replaceAll("'", '&#39;');
    }

    encodeAttribute(value) {
        return this.encodeHtmlEntities(value);
    }

    attributeValue(attributes, name) {
        const escapedName = String(name || '').replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
        const regex = new RegExp(`${escapedName}\\s*=\\s*(?:"([^"]*)"|'([^']*)'|([^\\s>]+))`, 'i');
        const match = regex.exec(String(attributes || ''));
        return match ? this.decodeHtmlEntities(match[1] || match[2] || match[3] || '') : '';
    }

    decodeHtmlEntities(value) {
        return String(value || '')
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .replaceAll('&quot;', '"')
            .replaceAll('&#39;', "'")
            .replaceAll('&amp;', '&');
    }

    isEmptyHtmlValue(value) {
        const source = String(value || '');
        if (!source.trim()) return true;
        const decoded = source.includes('&lt;') ? this.decodeHtmlEntities(source) : source;
        const normalized = decoded
            .replace(/<!--[\s\S]*?-->/g, '')
            .replace(/<br\s*\/?>/gi, '')
            .replace(/&nbsp;/gi, '')
            .trim();
        return !normalized;
    }

    normalizeBlockNodePathFromDeepPath(deepPath) {
        if (!Array.isArray(deepPath) || deepPath.length < 2) return null;
        if (deepPath[deepPath.length - 2] === 'attributes') {
            return deepPath.slice(0, -2);
        }
        return deepPath.slice(0, -1);
    }

    removeOwningNodeByDeepPath(contentBody, deepPath) {
        const nodePath = this.normalizeBlockNodePathFromDeepPath(deepPath);
        if (!nodePath || !this.removeNodeAtPath(contentBody, nodePath)) {
            return false;
        }
        const parentNodePath = nodePath.length >= 2 && nodePath[nodePath.length - 2] === 'children'
            ? nodePath.slice(0, -2)
            : null;
        if (parentNodePath?.length) {
            this.pruneEmptySectionColumnAncestors(contentBody, parentNodePath);
        }
        return true;
    }

    removeNodeAtPath(contentBody, nodePath) {
        if (!Array.isArray(nodePath) || !nodePath.length) return false;
        const indexSegment = nodePath[nodePath.length - 1];
        const parentPath = nodePath.slice(0, -1);
        const parent = this.getByPath(contentBody, parentPath);
        if (Array.isArray(parent)) {
            if (!this.isNumericSegment(indexSegment)) return false;
            const index = Number(indexSegment);
            if (Number.isNaN(index) || index < 0 || index >= parent.length) return false;
            parent.splice(index, 1);
            return true;
        }
        if (parent && typeof parent === 'object' && Object.prototype.hasOwnProperty.call(parent, indexSegment)) {
            delete parent[indexSegment];
            return true;
        }
        return false;
    }

    removeEmptyPlaceholderSections(root) {
        if (!root || !Array.isArray(root.children)) {
            return;
        }
        root.children = root.children.filter((child) => !this.isEmptyPlaceholderSection(child));
    }

    ensureEmptyPlaceholderIfNeeded(contentBody) {
        const rootKey = 'sfdc_cms:block';
        if (!contentBody || typeof contentBody !== 'object' || Array.isArray(contentBody)) {
            return;
        }
        if (!contentBody[rootKey]) {
            contentBody[rootKey] = this.buildRootNode();
        }
        const root = contentBody[rootKey];
        if (!root || !Array.isArray(root.children)) {
            return;
        }
        if (root.children.length === 0) {
            root.children.push(this.buildEmptySectionNode());
        }
    }

    isEmptyPlaceholderSection(node) {
        if (!node || typeof node !== 'object' || Array.isArray(node)) {
            return false;
        }
        if (String(node.definition || '').toLowerCase() !== 'lightning/section') {
            return false;
        }
        // Only a section whose columns hold no blocks at all is a placeholder. Native editor
        // blocks (text, image, button) keep their content in attributes this LWC does not know,
        // so content-based checks would treat them as empty and delete them.
        const columns = Array.isArray(node.children) ? node.children : [];
        return columns.every((column) => !Array.isArray(column?.children) || column.children.length === 0);
    }

    normalizeCmsNodeIds(node, depth = 0) {
        if (!node || depth > 18) {
            return;
        }
        if (Array.isArray(node)) {
            node.forEach((item) => this.normalizeCmsNodeIds(item, depth + 1));
            return;
        }
        if (typeof node === 'object') {
            // Only CMS layout nodes get a new id; ids inside attributes (images, links) are references.
            const isLayoutNode = node.type === 'block' && typeof node.definition === 'string';
            if (isLayoutNode && typeof node.id === 'string' && !this.isUuid(node.id)) {
                node.id = this.nextNodeId();
            }
            Object.keys(node).forEach((key) => this.normalizeCmsNodeIds(node[key], depth + 1));
        }
    }

    isUuid(value) {
        return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(String(value || ''));
    }

    nodeHasMeaningfulContent(node, depth = 0) {
        if (!node || depth > 8) {
            return false;
        }
        if (typeof node === 'string') {
            return !this.isEmptyHtmlValue(node);
        }
        if (Array.isArray(node)) {
            return node.some((item) => this.nodeHasMeaningfulContent(item, depth + 1));
        }
        if (typeof node === 'object') {
            const attributes = node.attributes || {};
            const htmlKeys = ['rawHtml', 'html', 'body', 'content'];
            if (htmlKeys.some((key) => typeof attributes[key] === 'string' && !this.isEmptyHtmlValue(attributes[key]))) {
                return true;
            }
            return Object.keys(node)
                .filter((key) => key !== 'id' && key !== 'type' && key !== 'definition' && key !== 'attributes')
                .some((key) => this.nodeHasMeaningfulContent(node[key], depth + 1));
        }
        return false;
    }

    pruneEmptySectionColumnAncestors(contentBody, startNodePath) {
        let currentPath = Array.isArray(startNodePath) ? [...startNodePath] : null;
        while (currentPath && currentPath.length >= 2) {
            const node = this.getByPath(contentBody, currentPath);
            if (!node || typeof node !== 'object' || Array.isArray(node)) break;
            const definition = String(node.definition || '').toLowerCase();
            if (definition === 'lightning/column') {
                if (Array.isArray(node.children) && node.children.length > 0) break;
                const sectionPath = currentPath.length >= 2 && currentPath[currentPath.length - 2] === 'children'
                    ? currentPath.slice(0, -2)
                    : null;
                if (!this.removeNodeAtPath(contentBody, currentPath)) break;
                currentPath = sectionPath;
                continue;
            }
            if (definition === 'lightning/section') {
                const children = Array.isArray(node.children) ? node.children : [];
                const hasContent = children.some((child) => Array.isArray(child?.children) && child.children.length > 0);
                if (hasContent) break;
                if (!this.removeNodeAtPath(contentBody, currentPath)) break;
                currentPath = currentPath.length >= 2 && currentPath[currentPath.length - 2] === 'children'
                    ? currentPath.slice(0, -2)
                    : null;
                continue;
            }
            break;
        }
    }

    isNumericSegment(segment) {
        return /^\d+$/.test(String(segment || ''));
    }

    buildRootNode() {
        return { type: 'block', id: this.nextNodeId(), definition: 'sfdc_cms/rootContentBlock', children: [] };
    }

    buildSectionNode(html) {
        return {
            type: 'block',
            id: this.nextNodeId(),
            definition: 'lightning/section',
            attributes: {
                stackOnMobile: true,
                'lightning:padding': '{!$brand.spacing.none}',
                'lightning:margin': '{!$brand.spacing.none}',
                'lightning:borderWidth': '{!$brand.borderWeight.none}',
                'lightning:borderRadius': '{!$brand.borderRadius.square}',
                'lightning:colorScheme': '{!$brand.colorScheme}'
            },
            children: [
                {
                    type: 'block',
                    id: this.nextNodeId(),
                    definition: 'lightning/column',
                    attributes: {
                        columnWidth: 12,
                        'lightning:verticalAlignment': 'top',
                        'lightning:padding': '{!$brand.spacing.none}',
                        'lightning:margin': '{!$brand.spacing.none}',
                        'lightning:borderWidth': '{!$brand.borderWeight.none}',
                        'lightning:borderRadius': '{!$brand.borderRadius.square}',
                        'lightning:colorScheme': '{!$brand.colorScheme}'
                    },
                    children: [
                        {
                            type: 'block',
                            id: this.nextNodeId(),
                            definition: 'lightning/html',
                            attributes: {
                                rawHtml: html,
                                'lightning:padding': '{!$brand.spacing.none}',
                                'lightning:margin': '{!$brand.spacing.none}',
                                'lightning:borderWidth': '{!$brand.borderWeight.none}',
                                'lightning:borderRadius': '{!$brand.borderRadius.square}',
                                'lightning:colorGroup': {
                                    backgroundColor: '{!$brand.colorScheme.root}',
                                    borderColor: '{!$brand.colorScheme.neutral}',
                                    linkColor: '{!$brand.colorScheme.primaryAccent}',
                                    textColor: '{!$brand.colorScheme.contrast}'
                                }
                            }
                        }
                    ]
                }
            ]
        };
    }

    buildEmptySectionNode() {
        return {
            type: 'block',
            id: this.nextNodeId(),
            definition: 'lightning/section',
            attributes: {
                stackOnMobile: true,
                'lightning:padding': '{!$brand.spacing.none}',
                'lightning:margin': '{!$brand.spacing.none}',
                'lightning:borderWidth': '{!$brand.borderWeight.none}',
                'lightning:borderRadius': '{!$brand.borderRadius.square}',
                'lightning:colorScheme': '{!$brand.colorScheme}'
            },
            children: [
                {
                    type: 'block',
                    id: this.nextNodeId(),
                    definition: 'lightning/column',
                    attributes: {
                        columnWidth: 12,
                        'lightning:verticalAlignment': 'top',
                        'lightning:padding': '{!$brand.spacing.none}',
                        'lightning:margin': '{!$brand.spacing.none}',
                        'lightning:borderWidth': '{!$brand.borderWeight.none}',
                        'lightning:borderRadius': '{!$brand.borderRadius.square}',
                        'lightning:colorScheme': '{!$brand.colorScheme}'
                    },
                    children: []
                }
            ]
        };
    }

    findFirstHtmlStringPath(node, path = [], depth = 0) {
        if (!node || depth > 12) return null;
        if (typeof node === 'string') {
            return /<\/?[a-z][\s\S]*>/i.test(node) ? path : null;
        }
        if (Array.isArray(node)) {
            for (let i = 0; i < node.length; i += 1) {
                const found = this.findFirstHtmlStringPath(node[i], [...path, i], depth + 1);
                if (found) return found;
            }
            return null;
        }
        if (typeof node === 'object') {
            const preferred = ['rawHtml', 'html', 'body', 'content'];
            for (const key of preferred) {
                if (typeof node[key] === 'string') {
                    return [...path, key];
                }
            }
            for (const key of Object.keys(node)) {
                const found = this.findFirstHtmlStringPath(node[key], [...path, key], depth + 1);
                if (found) return found;
            }
        }
        return null;
    }

    resolveContentBody(data) {
        return data?.data?.contentBody || data?.contentBody || data?.data?.data?.contentBody || data?.content?.contentBody || null;
    }

    clone(value) {
        return value ? JSON.parse(JSON.stringify(value)) : null;
    }

    nextNodeId() {
        return this.generateUuid();
    }

    generateUuid() {
        if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
            return crypto.randomUUID();
        }
        return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (character) => {
            const random = Math.floor(Math.random() * 16);
            const value = character === 'x' ? random : (random & 0x3) | 0x8;
            return value.toString(16);
        });
    }

    getByPath(root, path) {
        return path.reduce((node, key) => (node ? node[key] : undefined), root);
    }

    setByPath(root, path, value) {
        const parent = path.slice(0, -1).reduce((node, key) => (node ? node[key] : undefined), root);
        if (parent) parent[path[path.length - 1]] = value;
    }

    fail(title, message) {
        this.errorMessage = message;
        this.dispatchEvent(new ShowToastEvent({ title, message, variant: 'error' }));
    }

    errorText(error) {
        return error?.body?.message || error?.message || 'Unexpected error.';
    }

    async loadTrustedSiteUrls() {
        if (this.trustedSiteUrls.length) {
            return;
        }
        try {
            this.trustedSiteUrls = await listTrustedSiteUrls();
            this.trustedSitesLoaded = true;
            this.checkSelectedBrandUrls();
        } catch (error) {
            this.trustedUrlWarning = this.errorText(error);
        }
    }

    checkSelectedBrandUrls() {
        if (!this.selectedBrand) {
            return;
        }
        this.warnIfUntrustedUrl(this.selectedBrand.logoUrl, 'Brand logo image', 'img');
        this.warnIfUntrustedUrl(this.selectedBrand.fontStylesheetUrl, 'Brand font stylesheet', 'style');
        this.warnForGoogleFontFiles(this.selectedBrand.fontStylesheetUrl);
    }

    checkCurrentFieldUrls() {
        (this.sectionDetail?.fields || []).forEach((field) => {
            this.warnForFieldUrl(field.fieldKey, this.fieldValues[field.fieldKey]);
        });
    }

    warnForFieldUrl(fieldKey, value) {
        const definition = (this.sectionDetail?.fields || []).find((field) => field.fieldKey === fieldKey);
        if (!definition || (definition.fieldType !== 'ImageUrl' && definition.fieldType !== 'VideoUrl')) {
            return;
        }
        this.warnIfUntrustedUrl(value, definition.label || fieldKey, definition.fieldType === 'ImageUrl' ? 'img' : 'media');
    }

    warnIfUntrustedUrl(value, label, directive = null) {
        if (!this.trustedSitesLoaded || !value || this.isTrustedUrl(value, directive)) {
            return;
        }
        const url = this.safeUrl(value);
        const warningKey = `${directive || 'url'}:${url?.origin || value}`;
        if (!url || this.warnedExternalUrls.has(warningKey)) {
            return;
        }
        this.warnedExternalUrls.add(warningKey);
        this.trustedUrlWarning = this.trustedUrlWarningMessage(url, label, directive);
        this.trustedUrlOrigin = url.origin;
        this.dispatchEvent(new ShowToastEvent({ title: 'Trusted URL warning', message: this.trustedUrlWarning, variant: 'warning' }));
    }

    warnForGoogleFontFiles(value) {
        const url = this.safeUrl(value);
        if (url?.hostname?.toLowerCase().endsWith('googleapis.com')) {
            this.warnIfUntrustedUrl('https://fonts.gstatic.com', 'Google Fonts font files', 'font');
        }
    }

    openTrustedUrlsSetup() {
        window.open('/lightning/setup/SecurityCspTrustedSite/home', '_blank');
    }

    isTrustedUrl(value, directive = null) {
        const target = this.safeUrl(value);
        if (!target || target.origin === window.location.origin) {
            return true;
        }
        return this.trustedSiteUrls.some((trustedUrl) => this.matchesTrustedSite(target, trustedUrl, directive));
    }

    safeUrl(value) {
        const text = String(value || '').trim();
        if (!text || text.includes('%%') || text.startsWith('#') || text.startsWith('{{')) {
            return null;
        }
        try {
            const url = new URL(text, window.location.origin);
            return url.protocol === 'http:' || url.protocol === 'https:' ? url : null;
        } catch (e) {
            return null;
        }
    }

    trustedUrlWarningMessage(url, label, directive) {
        const matchingSite = this.findMatchingTrustedSite(url);
        const directiveLabel = DIRECTIVE_LABELS[directive] || 'the required CSP directive';
        if (matchingSite && !this.isTrustedSiteContextApplicable(matchingSite)) {
            return `${label} uses ${url.origin}, and the matching Trusted URL ${this.trustedSiteLabel(matchingSite)} is not active for Lightning Experience. Use context All or Lightning Experience in Setup > Security > Trusted URLs.`;
        }
        if (matchingSite && directive && !this.isTrustedSiteDirectiveApplicable(matchingSite, directive)) {
            return `${label} uses ${url.origin}, and the matching Trusted URL ${this.trustedSiteLabel(matchingSite)} is not enabled for ${directiveLabel}. Enable ${directiveLabel} in Setup > Security > Trusted URLs.`;
        }
        if (!directive) {
            return `${label} uses ${url.origin}, which is not configured as an active Salesforce Trusted URL. Add it in Setup > Security > Trusted URLs if the builder needs to load that resource.`;
        }
        return `${label} uses ${url.origin}, which is not configured as an active Salesforce Trusted URL for ${directiveLabel}. Add it in Setup > Security > Trusted URLs if the builder needs to load that resource.`;
    }

    findMatchingTrustedSite(target) {
        return this.trustedSiteUrls.find((trustedUrl) => this.matchesTrustedSiteEndpoint(target, trustedUrl));
    }

    matchesTrustedSite(target, trustedUrl, directive = null) {
        return this.matchesTrustedSiteEndpoint(target, trustedUrl) && this.isTrustedSiteContextApplicable(trustedUrl) && this.isTrustedSiteDirectiveApplicable(trustedUrl, directive);
    }

    matchesTrustedSiteEndpoint(target, trustedUrl) {
        const site = this.trustedSiteParts(trustedUrl);
        if (!site || site.protocol !== target.protocol) {
            return false;
        }
        const trustedHost = site.hostname;
        const targetHost = target.hostname.toLowerCase();
        if (trustedHost.startsWith('*.')) {
            const baseHost = trustedHost.substring(2);
            return targetHost.endsWith(`.${baseHost}`);
        }
        return trustedHost === targetHost;
    }

    trustedSiteParts(trustedUrl) {
        const text = String(this.trustedSiteEndpoint(trustedUrl) || '').trim();
        const match = text.match(/^(https?):\/\/([^/?#:]+)(?::\d+)?(?:[/?#]|$)/i);
        if (!match) {
            return null;
        }
        return {
            protocol: `${match[1].toLowerCase()}:`,
            hostname: match[2].toLowerCase()
        };
    }

    trustedSiteEndpoint(trustedUrl) {
        return typeof trustedUrl === 'string' ? trustedUrl : trustedUrl?.endpointUrl;
    }

    trustedSiteLabel(trustedUrl) {
        return this.trustedSiteEndpoint(trustedUrl) || 'the matching Trusted URL';
    }

    isTrustedSiteContextApplicable(trustedUrl) {
        if (typeof trustedUrl === 'string') {
            return true;
        }
        const context = String(trustedUrl?.context || '').toLowerCase();
        return !context || context === 'all' || context === 'lex';
    }

    isTrustedSiteDirectiveApplicable(trustedUrl, directive) {
        if (!directive || typeof trustedUrl === 'string') {
            return true;
        }
        const field = DIRECTIVE_FIELDS[directive];
        return !field || trustedUrl?.[field] === true;
    }
}