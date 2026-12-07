import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getHomeSummary from '@salesforce/apex/AsUgoContentGeneratorController.getHomeSummary';

export default class AsugoGeneratorHome extends NavigationMixin(LightningElement) {
    @wire(getHomeSummary)
    summary;

    get totalBrands() {
        return this.summary.data?.totalBrands || 0;
    }

    get emailBlocks() {
        const data = this.summary.data;
        return data ? (data.emailOnlyBlocks || 0) + (data.sharedBlocks || 0) : 0;
    }

    get landingBlocks() {
        const data = this.summary.data;
        return data ? (data.landingOnlyBlocks || 0) + (data.sharedBlocks || 0) : 0;
    }

    get errorMessage() {
        const error = this.summary.error;
        return error?.body?.message || error?.message || 'Content Generator home data could not be loaded.';
    }

    openInstructions() {
        this.navigateToTab('asugo_Accelerator_Docs');
    }

    openBlocks() {
        this.navigateToTab('asugo_Preview_Blocks');
    }

    navigateToTab(apiName) {
        this[NavigationMixin.Navigate]({
            type: 'standard__navItemPage',
            attributes: {
                apiName
            }
        });
    }
}