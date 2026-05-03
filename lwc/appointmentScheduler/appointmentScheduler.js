import { api, LightningElement, track } from 'lwc';
import getAvailableSlots from '@salesforce/apex/AppointmentSchedulerController.getAvailableSlots';

export default class AppointmentScheduler extends LightningElement {

    @api accountId      = '001bm0000206ioaAAA';
    @api practitionerId = '003bm00001ESNE1AAP';
    

    @track selectedDate;
    @track availableSlots = [];
    @track selectedSlot;

    minDate;

    get slotsAvailable() {
        return this.availableSlots.length > 0;
    }

    connectedCallback() {
        console.log('✅ [LWC] AppointmentScheduler loaded');
        console.log('✅ [LWC] AccountId:', this.accountId);
        console.log('✅ [LWC] PractitionerId:', this.practitionerId);
        this.setMinDate();
    }

    setMinDate() {
        const today = new Date();
        this.minDate = today.toISOString().split('T')[0];
    }

    getSlots() {
        if (!this.selectedDate) return;
        console.log('🔄 [LWC] Fetching slots for:', this.selectedDate);

        getAvailableSlots({
            accountId:      this.accountId,
            practitionerId: this.practitionerId,
            selectedDate:   this.selectedDate
        })
        .then(result => {
            console.log('✅ [LWC] Slots received:', result);
            if (result && result.length > 0 && result[0].stime) {
                const slotMap = result[0].stime;
                this.availableSlots = Object.keys(slotMap).map(time => ({
                    time,
                    available: slotMap[time],
                    className: slotMap[time] ? 'slot clickable' : 'slot disabled'
                }));
            } else {
                this.availableSlots = [];
            }
        })
        .catch(error => {
            console.error('❌ [LWC] Apex Error:', error);
            this.availableSlots = [];
        });
    }

    handleDateChange(event) {
        const val = event.target.value;                 // ✅ fixed
        console.log('📅 [LWC] Date changed to:', val); // ✅ fixed

        const selected = new Date(val);                 // ✅ fixed
        if (selected.getDay() === 0 || selected.getDay() === 6) {
            alert('Weekends are not allowed. Please select a weekday.');
            return;
        }

        this.selectedDate  = val;                       // ✅ fixed
        this.selectedSlot  = null;
        this.availableSlots = [];
        this.updateValue();
        this.getSlots();
    }

    handleSlotClick(event) {
        if (event.currentTarget.dataset.available !== 'true') return;

        this.selectedSlot = event.currentTarget.dataset.slot;
        console.log('✅ [LWC] Slot Selected:', this.selectedSlot);

        this.template.querySelectorAll('.slot')
            .forEach(el => el.classList.remove('selected'));
        event.currentTarget.classList.add('selected');

        this.updateValue();
    }

    updateValue() {
        this._value = {
            accountId:      this.accountId,
            practitionerId: this.practitionerId,
            selectedDate:   this.selectedDate,
            selectedSlot:   this.selectedSlot
        };
        console.log('🚀 [LWC] Dispatching valuechange:', this._value);

        this.dispatchEvent(new CustomEvent('valuechange', {
            detail: { value: this._value }
        }));
    }
}