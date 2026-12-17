import { LightningElement, wire } from 'lwc';
import getData from '@salesforce/apex/NfeDashboardController.getData';

export default class NfeDashboard extends LightningElement {
    data;
    supplierRows = [];
    divergenceRows = [];
    errorMessage = '';
    loaded = false;

    @wire(getData)
    wiredData({ data, error }) {
        this.loaded = true;
        if (data) {
            this.data = data;
            this.errorMessage = '';
            this.supplierRows = (data.topSuppliers || []).map((text, index) => ({
                key: `supplier-${index}`,
                text
            }));
            this.divergenceRows = (data.recentDivergences || []).map((text, index) => ({
                key: `divergence-${index}`,
                text
            }));
        } else if (error) {
            this.data = undefined;
            this.errorMessage =
                (error.body && error.body.message) || 'Não foi possível carregar o painel.';
        }
    }

    get averageApprovalLabel() {
        if (!this.data) {
            return '';
        }
        const hours = Number(this.data.averageApprovalHours || 0);
        return `${hours.toFixed(1).replace('.', ',')} h`;
    }

    get hasSuppliers() {
        return this.supplierRows.length > 0;
    }

    get hasDivergences() {
        return this.divergenceRows.length > 0;
    }
}
