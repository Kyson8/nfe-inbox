import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getReview from '@salesforce/apex/NfeInvoiceReviewController.getReview';
import startReview from '@salesforce/apex/NfeInvoiceReviewController.startReview';
import approveInvoice from '@salesforce/apex/NfeInvoiceReviewController.approveInvoice';
import rejectInvoice from '@salesforce/apex/NfeInvoiceReviewController.rejectInvoice';
import linkPurchaseOrder from '@salesforce/apex/NfeInvoiceReviewController.linkPurchaseOrder';
import searchPurchaseOrders from '@salesforce/apex/NfeInvoiceReviewController.searchPurchaseOrders';

export default class NfeInvoiceReview extends LightningElement {
    @api recordId;

    review;
    isLoading = true;
    isBusy = false;
    errorMessage = '';
    showRejectForm = false;
    rejectReason = '';
    selectedPurchaseOrderId = '';
    orderSearchTerm = '';
    orderSearchResults = null;
    orderSearchTruncated = false;
    isSearchingOrders = false;

    connectedCallback() {
        this.loadReview();
    }

    get hasReview() {
        return Boolean(this.review);
    }

    get statusBadgeClass() {
        if (!this.review) {
            return 'status-badge';
        }
        if (this.review.status === 'Approved') {
            return 'status-badge badge-success';
        }
        if (this.review.status === 'Rejected') {
            return 'status-badge badge-rejected';
        }
        if (this.review.status === 'WithDivergence') {
            return 'status-badge badge-divergent';
        }
        if (this.review.status === 'UnderReview') {
            return 'status-badge badge-review';
        }
        return 'status-badge badge-neutral';
    }

    get hasOrderOptions() {
        return Boolean(
            this.review &&
                this.review.purchaseOrderOptions &&
                this.review.purchaseOrderOptions.length > 0
        );
    }

    get purchaseOrderOptions() {
        if (this.orderSearchResults !== null) {
            return this.orderSearchResults;
        }
        return this.review && this.review.purchaseOrderOptions
            ? this.review.purchaseOrderOptions
            : [];
    }

    get hasOrderSearch() {
        return this.orderSearchResults !== null;
    }

    get orderSearchEmpty() {
        return Boolean(this.orderSearchResults && this.orderSearchResults.length === 0);
    }

    get orderSearchDisabled() {
        return (
            this.isBusy ||
            this.isSearchingOrders ||
            !this.orderSearchTerm ||
            this.orderSearchTerm.trim().length < 2
        );
    }

    get orderSearchBusy() {
        return this.isBusy || this.isSearchingOrders;
    }

    get linkOrderDisabled() {
        return this.isBusy || !this.selectedPurchaseOrderId;
    }

    get showReviewActions() {
        return !this.showRejectForm;
    }

    get purchaseOrderCheckClass() {
        if (!this.review || !this.review.purchaseOrderCheck) {
            return 'po-check';
        }
        if (this.review.purchaseOrderCheck.includes('Conferência conforme')) {
            return 'po-check po-check-ok';
        }
        return 'po-check po-check-error';
    }

    async loadReview() {
        if (!this.recordId) {
            return;
        }
        this.isLoading = true;
        this.errorMessage = '';
        try {
            this.applyReview(await getReview({ invoiceId: this.recordId }));
        } catch (error) {
            this.review = undefined;
            this.errorMessage = this.extractErrorMessage(error);
        } finally {
            this.isLoading = false;
        }
    }

    async handleStartReview() {
        await this.runAction(() =>
            startReview({ invoiceId: this.recordId })
        );
    }

    async handleApprove() {
        await this.runAction(
            () => approveInvoice({ invoiceId: this.recordId }),
            'NF-e aprovada'
        );
    }

    handleRejectClick() {
        this.showRejectForm = true;
        this.rejectReason = '';
        this.errorMessage = '';
    }

    handleCancelReject() {
        this.showRejectForm = false;
        this.rejectReason = '';
    }

    handleRejectReasonChange(event) {
        this.rejectReason =
            event.detail && event.detail.value !== undefined
                ? event.detail.value
                : event.target.value;
    }

    async handleConfirmReject() {
        if (!this.rejectReason || !this.rejectReason.trim()) {
            this.showToast('Motivo obrigatório', 'Informe o motivo da rejeição.', 'warning');
            return;
        }
        const updated = await this.runAction(() =>
            rejectInvoice({
                invoiceId: this.recordId,
                reason: this.rejectReason
            })
        );
        if (updated) {
            this.showRejectForm = false;
            this.rejectReason = '';
        }
    }

    handleOrderChange(event) {
        this.selectedPurchaseOrderId = event.detail.value;
    }

    handleOrderSearchChange(event) {
        this.orderSearchTerm = event.detail.value;
    }

    async handleOrderSearch() {
        if (this.orderSearchDisabled) {
            return;
        }
        this.isSearchingOrders = true;
        this.errorMessage = '';
        try {
            const result = await searchPurchaseOrders({
                invoiceId: this.recordId,
                term: this.orderSearchTerm
            });
            this.orderSearchResults = result.options;
            this.orderSearchTruncated = result.truncated;
            this.selectedPurchaseOrderId = '';
        } catch (error) {
            this.errorMessage = this.extractErrorMessage(error);
        } finally {
            this.isSearchingOrders = false;
        }
    }

    handleClearOrderSearch() {
        this.orderSearchTerm = '';
        this.orderSearchResults = null;
        this.orderSearchTruncated = false;
        this.selectedPurchaseOrderId = '';
    }

    async handleLinkOrder() {
        if (this.linkOrderDisabled) {
            return;
        }
        await this.runAction(
            () =>
                linkPurchaseOrder({
                    invoiceId: this.recordId,
                    purchaseOrderId: this.selectedPurchaseOrderId
                }),
            'Pedido vinculado e conferido'
        );
    }

    async runAction(action, successTitle) {
        this.isBusy = true;
        this.errorMessage = '';
        try {
            const updated = await action();
            this.applyReview(updated);
            if (successTitle) {
                this.showToast('Atualizado', successTitle, 'success');
            }
            return updated;
        } catch (error) {
            this.errorMessage = this.extractErrorMessage(error);
            return undefined;
        } finally {
            this.isBusy = false;
        }
    }

    applyReview(data) {
        this.review = data;
        this.selectedPurchaseOrderId = data.purchaseOrderId || '';
    }

    showToast(title, message, variant) {
        this.dispatchEvent(
            new ShowToastEvent({
                title,
                message,
                variant
            })
        );
    }

    extractErrorMessage(error) {
        if (error && error.body && error.body.message) {
            return error.body.message;
        }
        if (error && error.message) {
            return error.message;
        }
        return 'Não foi possível concluir a ação.';
    }
}
