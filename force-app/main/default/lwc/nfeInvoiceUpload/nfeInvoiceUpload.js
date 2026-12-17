import { LightningElement } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import importXml from '@salesforce/apex/NfeInvoiceController.importXml';

const MAX_XML_BYTES = 750000;

export default class NfeInvoiceUpload extends NavigationMixin(LightningElement) {
    fileName = '';
    fileContent = '';
    isSubmitting = false;
    errorMessage = '';
    result;

    get buttonLabel() {
        return this.isSubmitting ? 'Importando...' : 'Importar NF-e';
    }

    get isDisabled() {
        return this.isSubmitting || !this.fileContent;
    }

    get hasResult() {
        return this.result !== undefined;
    }

    get hasDivergence() {
        return Boolean(this.result && this.result.divergenceReason);
    }

    async handleFileChange(event) {
        this.errorMessage = '';
        this.result = undefined;
        this.fileContent = '';

        const file =
            event.detail.files && event.detail.files.length > 0 ? event.detail.files[0] : null;
        this.fileName = file ? file.name : '';
        if (!file) {
            return;
        }
        if (!file.name.toLowerCase().endsWith('.xml')) {
            this.errorMessage = 'Selecione um arquivo .xml.';
            return;
        }
        if (file.size > MAX_XML_BYTES) {
            this.errorMessage = 'O XML passou do limite de 750 KB deste MVP.';
            return;
        }

        try {
            this.fileContent = await file.text();
        } catch (e) {
            this.errorMessage = 'Não foi possível ler o arquivo.';
        }
    }

    async handleImport() {
        if (this.isDisabled) {
            return;
        }
        this.isSubmitting = true;
        this.errorMessage = '';
        this.result = undefined;

        try {
            this.result = await importXml({
                xmlContent: this.fileContent,
                fileName: this.fileName
            });
        } catch (error) {
            this.errorMessage = this.extractErrorMessage(error);
        } finally {
            this.isSubmitting = false;
        }
    }

    extractErrorMessage(error) {
        if (error && error.body && error.body.message) {
            return error.body.message;
        }
        if (error && error.message) {
            return error.message;
        }
        return 'Não foi possível importar a NF-e.';
    }

    openInvoice() {
        if (!this.result) {
            return;
        }
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: this.result.invoiceId,
                objectApiName: 'NfeInvoice__c',
                actionName: 'view'
            }
        });
    }

    resetForm() {
        this.fileName = '';
        this.fileContent = '';
        this.errorMessage = '';
        this.result = undefined;
        const fileInput = this.template.querySelector('lightning-input');
        if (fileInput) {
            fileInput.value = null;
        }
    }
}
