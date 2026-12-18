import { LightningElement } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import previewXml from '@salesforce/apex/NfeInvoiceController.previewXml';
import importXml from '@salesforce/apex/NfeInvoiceController.importXml';

const MAX_XML_BYTES = 750000;

export default class NfeInvoiceUpload extends NavigationMixin(LightningElement) {
    selectedFiles = [];
    fileItems = [];
    fileName = '';
    fileSizeLabel = '';
    isPreviewing = false;
    isSubmitting = false;
    progressText = '';
    errorMessage = '';
    preview;
    singleResult;
    results = [];
    summary;
    shouldFocusResult = false;
    isDragging = false;
    previewRequestId = 0;

    get hasSelectedFiles() {
        return this.selectedFiles.length > 0;
    }

    get isSingleFile() {
        return this.selectedFiles.length === 1;
    }

    get hasMultipleFiles() {
        return this.selectedFiles.length > 1;
    }

    get hasResults() {
        return Boolean(this.singleResult) || this.results.length > 0;
    }

    get showImportArea() {
        return !this.hasResults;
    }

    get showPreview() {
        return Boolean(this.preview) && !this.hasResults;
    }

    get showBatchResults() {
        return Boolean(this.summary);
    }

    get hasSingleResult() {
        return Boolean(this.singleResult);
    }

    get dropzoneClass() {
        return this.isDragging ? 'file-dropzone file-dropzone-dragging' : 'file-dropzone';
    }

    get isUploadDisabled() {
        if (this.isSubmitting || this.isPreviewing || !this.hasSelectedFiles || this.hasResults) {
            return true;
        }
        if (this.isSingleFile) {
            return !this.preview || this.preview.duplicate;
        }
        return false;
    }

    get buttonLabel() {
        if (this.isSubmitting) {
            return 'Importando...';
        }
        if (this.hasMultipleFiles) {
            return `Importar ${this.selectedFiles.length} NF-es`;
        }
        return 'Importar NF-e';
    }

    get singleBadgeLabel() {
        if (!this.singleResult) {
            return '';
        }
        return this.singleResult.duplicate ? 'Já importada' : this.singleResult.statusLabel;
    }

    get singleBadgeClass() {
        if (!this.singleResult) {
            return 'slds-badge';
        }
        if (this.singleResult.duplicate) {
            return 'slds-badge badge-duplicate';
        }
        if (this.singleResult.status === 'WithDivergence') {
            return 'slds-badge badge-divergent';
        }
        if (this.singleResult.status === 'Rejected') {
            return 'slds-badge badge-rejected';
        }
        return 'slds-badge badge-success';
    }

    get singleOpenLabel() {
        return this.singleResult && this.singleResult.duplicate
            ? 'Abrir nota existente'
            : 'Abrir nota';
    }

    get singleIsDivergent() {
        return Boolean(this.singleResult && this.singleResult.status === 'WithDivergence');
    }

    get singleHasItems() {
        return Boolean(
            this.singleResult &&
                this.singleResult.items &&
                this.singleResult.items.length > 0
        );
    }

    renderedCallback() {
        if (this.shouldFocusResult) {
            this.shouldFocusResult = false;
            const heading = this.template.querySelector('.result-heading');
            if (heading) {
                heading.focus();
            }
        }
    }

    handleFileChange(event) {
        let rawFiles = [];
        if (event.detail && event.detail.files) {
            rawFiles = event.detail.files;
        } else if (event.target && event.target.files) {
            rawFiles = event.target.files;
        }
        this.processFiles(rawFiles);
    }

    openFilePicker() {
        const fileInput = this.template.querySelector('[data-id="fileInput"]');
        if (fileInput && !fileInput.disabled) {
            fileInput.click();
        }
    }

    handleDragOver(event) {
        event.preventDefault();
        if (!this.isSubmitting) {
            this.isDragging = true;
        }
    }

    handleDragLeave() {
        this.isDragging = false;
    }

    handleDrop(event) {
        event.preventDefault();
        this.isDragging = false;
        if (this.isSubmitting) {
            return;
        }
        this.processFiles(event.dataTransfer.files);
    }

    async processFiles(rawFiles) {
        this.previewRequestId++;
        const requestId = this.previewRequestId;
        this.clearResults();
        this.errorMessage = '';
        this.preview = undefined;
        this.isPreviewing = false;
        this.selectedFiles = [];
        this.fileItems = [];
        this.fileName = '';
        this.fileSizeLabel = '';

        const files = Array.from(rawFiles);
        if (files.length === 0) {
            return;
        }

        const accepted = [];
        const rejected = [];
        for (const file of files) {
            if (!file.name.toLowerCase().endsWith('.xml') || file.size > MAX_XML_BYTES) {
                rejected.push(file.name);
            } else {
                accepted.push(file);
            }
        }
        if (rejected.length > 0) {
            this.errorMessage = `Arquivo(s) inválido(s): ${rejected.join(
                ', '
            )}. Use apenas .xml de até 750 KB.`;
            return;
        }

        this.selectedFiles = accepted;
        this.fileItems = accepted.map((file, index) => ({
            key: `${index}-${file.name}`,
            name: file.name,
            sizeLabel: this.formatBytes(file.size)
        }));

        if (accepted.length === 1) {
            this.fileName = accepted[0].name;
            this.fileSizeLabel = this.formatBytes(accepted[0].size);
            await this.loadPreview(accepted[0], requestId);
        }
    }

    async loadPreview(file, requestId) {
        this.isPreviewing = true;
        this.errorMessage = '';
        try {
            const xmlContent = await this.readFile(file);
            if (requestId !== this.previewRequestId) {
                return;
            }
            const preview = await previewXml({ xmlContent });
            if (requestId !== this.previewRequestId) {
                return;
            }
            this.preview = preview;
        } catch (error) {
            if (requestId !== this.previewRequestId) {
                return;
            }
            this.preview = undefined;
            this.errorMessage = this.extractErrorMessage(error);
        } finally {
            if (requestId === this.previewRequestId) {
                this.isPreviewing = false;
            }
        }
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
        if (this.isUploadDisabled) {
            return;
        }
        this.errorMessage = '';
        this.isSubmitting = true;
        this.singleResult = undefined;
        this.results = [];
        this.summary = null;
        this.progressText = 'Importando...';

        const files = this.selectedFiles;
        try {
            if (files.length === 1) {
                const file = files[0];
                const xmlContent = await this.readFile(file);
                this.singleResult = await importXml({
                    xmlContent,
                    fileName: file.name
                });
                this.focusResultAfterRender();
            } else {
                const rows = [];
                for (let i = 0; i < files.length; i++) {
                    const file = files[i];
                    this.progressText = `Importando ${i + 1} de ${files.length}: ${file.name}`;
                    try {
                        const xmlContent = await this.readFile(file);
                        const result = await importXml({
                            xmlContent,
                            fileName: file.name
                        });
                        rows.push(this.toRow(result));
                    } catch (error) {
                        rows.push(this.toErrorRow(file, error));
                    }
                    this.results = [...rows];
                }
                this.summary = this.buildSummary(rows);
                this.results = [...rows];
                this.focusResultAfterRender();
            }
        } catch (error) {
            this.errorMessage = this.extractErrorMessage(error);
        } finally {
            this.isSubmitting = false;
            this.progressText = '';
        }
    }

    toRow(result) {
        let outcome = 'imported';
        let outcomeLabel = 'Importada';
        let badgeClass = 'slds-badge badge-success';
        if (result.duplicate) {
            outcome = 'duplicate';
            outcomeLabel = 'Já importada';
            badgeClass = 'slds-badge badge-duplicate';
        } else if (result.status === 'WithDivergence') {
            outcome = 'divergent';
            outcomeLabel = 'Com divergência';
            badgeClass = 'slds-badge badge-divergent';
        }
        return {
            key: `${result.fileName || ''}-${result.invoiceId || result.accessKey || outcome}`,
            fileName: result.fileName,
            invoiceId: result.invoiceId,
            invoiceName: result.invoiceName,
            message: result.message,
            outcome,
            outcomeLabel,
            badgeClass
        };
    }

    toErrorRow(file, error) {
        return {
            key: `error-${file.name}`,
            fileName: file.name,
            invoiceId: null,
            invoiceName: null,
            message: this.extractErrorMessage(error),
            outcome: 'error',
            outcomeLabel: 'Erro',
            badgeClass: 'slds-badge badge-rejected'
        };
    }

    buildSummary(rows) {
        const summary = {
            total: rows.length,
            imported: 0,
            duplicate: 0,
            divergent: 0,
            error: 0,
            text: ''
        };
        for (const row of rows) {
            if (row.outcome === 'imported') {
                summary.imported++;
            } else if (row.outcome === 'duplicate') {
                summary.duplicate++;
            } else if (row.outcome === 'divergent') {
                summary.divergent++;
            } else {
                summary.error++;
            }
        }
        summary.text =
            `${summary.imported} importada(s) · ` +
            `${summary.divergent} com divergência · ` +
            `${summary.duplicate} já importada(s) · ` +
            `${summary.error} erro(s)`;
        return summary;
    }

    focusResultAfterRender() {
        this.shouldFocusResult = true;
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

    navigateToInvoice(recordId) {
        if (!recordId) {
            return;
        }
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId,
                objectApiName: 'NfeInvoice__c',
                actionName: 'view'
            }
        });
    }

    openInvoice() {
        if (this.singleResult && this.singleResult.invoiceId) {
            this.navigateToInvoice(this.singleResult.invoiceId);
        }
    }

    openPreviewInvoice() {
        if (this.preview && this.preview.invoiceId) {
            this.navigateToInvoice(this.preview.invoiceId);
        }
    }

    openRowInvoice(event) {
        this.navigateToInvoice(event.currentTarget.dataset.id);
    }

    clearResults() {
        this.singleResult = undefined;
        this.results = [];
        this.summary = null;
        this.shouldFocusResult = false;
    }

    resetForm() {
        this.previewRequestId++;
        this.selectedFiles = [];
        this.fileItems = [];
        this.fileName = '';
        this.fileSizeLabel = '';
        this.isPreviewing = false;
        this.isSubmitting = false;
        this.progressText = '';
        this.errorMessage = '';
        this.preview = undefined;
        this.isDragging = false;
        this.clearResults();
        const fileInput = this.template.querySelector('[data-id="fileInput"]');
        if (fileInput) {
            fileInput.value = '';
        }
    }
}
