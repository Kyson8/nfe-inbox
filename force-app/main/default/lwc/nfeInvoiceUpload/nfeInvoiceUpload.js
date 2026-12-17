import { LightningElement } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import importXml from '@salesforce/apex/NfeInvoiceController.importXml';

const MAX_XML_BYTES = 750000;

export default class NfeInvoiceUpload extends NavigationMixin(LightningElement) {
    fileName = '';
    fileSizeLabel = '';
    selectedFile = null;
    isSubmitting = false;
    errorMessage = '';
    result;

    get buttonLabel() {
        return this.isSubmitting ? 'Importando...' : 'Importar NF-e';
    }

    get isDisabled() {
        return this.isSubmitting || !this.selectedFile || this.hasResult;
    }

    get hasSelectedFile() {
        return Boolean(this.selectedFile);
    }

    get hasResult() {
        return this.result !== undefined;
    }

    get hasDivergence() {
        return Boolean(this.result && this.result.divergenceReason);
    }

    handleFileChange(event) {
        this.errorMessage = '';
        this.result = undefined;
        this.selectedFile = null;
        this.fileName = '';
        this.fileSizeLabel = '';

        const files = event.detail.files || event.target.files;
        const file = files && files.length > 0 ? files[0] : null;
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

        this.selectedFile = file;
        this.fileName = file.name;
        this.fileSizeLabel = this.formatBytes(file.size);
    }

    formatBytes(bytes) {
        if (bytes < 1024) {
            return `${bytes} B`;
        }
        return `${(bytes / 1024).toFixed(1).replace('.', ',')} KB`;
    }

    readFile(file) {
        return new Promise((resolve, reject) => {
            const reader = new FileReader();
            reader.onload = () => resolve(reader.result);
            reader.onerror = () => reject(new Error('Não foi possível ler o arquivo.'));
            reader.readAsText(file, 'UTF-8');
        });
    }

    async handleImport() {
        if (this.isDisabled) {
            return;
        }
        this.isSubmitting = true;
        this.errorMessage = '';
        this.result = undefined;

        try {
            const xmlContent = await this.readFile(this.selectedFile);
            this.result = await importXml({
                xmlContent,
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
        this.fileSizeLabel = '';
        this.selectedFile = null;
        this.errorMessage = '';
        this.result = undefined;
        const fileInput = this.template.querySelector('[data-id="fileInput"]');
        if (fileInput) {
            fileInput.value = '';
        }
    }
}
