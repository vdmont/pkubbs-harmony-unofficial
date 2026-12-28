import { Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import { SafeLogger } from '@pkubbs/common_core';
import { TopTenWidgetSnapshot, TopTenWidgetSnapshotStore } from '../services/TopTenWidgetSnapshotStore';

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const params: Record<string, Object> = (want.parameters ?? {}) as Record<string, Object>;
    const formId: string = String(params[formInfo.FormParam.IDENTITY_KEY] ?? '');
    const dimRaw: number = Number(params[formInfo.FormParam.DIMENSION_KEY] ?? formInfo.FormDimension.Dimension_2_4);
    const maxItems: number = dimRaw === formInfo.FormDimension.Dimension_4_4 ? 6 : 3;
    TopTenWidgetSnapshotStore.registerForm(this.context, formId, maxItems);
    const snapshot: TopTenWidgetSnapshot | null = TopTenWidgetSnapshotStore.readSnapshot(this.context);
    return formBindingData.createFormBindingData(
      TopTenWidgetSnapshotStore.buildBindingPayload(snapshot, maxItems)
    );
  }

  onUpdateForm(formId: string): void {
    this.refreshFormFromSnapshot(formId);
  }

  onFormEvent(formId: string, _message: string): void {
    this.refreshFormFromSnapshot(formId);
  }

  onRemoveForm(formId: string): void {
    TopTenWidgetSnapshotStore.unregisterForm(this.context, formId);
  }

  onAcquireFormState(_want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }

  private refreshFormFromSnapshot(formId: string): void {
    const maxItems: number = TopTenWidgetSnapshotStore.getMaxItemsForForm(this.context, formId);
    const snapshot: TopTenWidgetSnapshot | null = TopTenWidgetSnapshotStore.readSnapshot(this.context);
    try {
      const data: formBindingData.FormBindingData = formBindingData.createFormBindingData(
        TopTenWidgetSnapshotStore.buildBindingPayload(snapshot, maxItems)
      );
      formProvider.updateForm(formId, data).catch((err: BusinessError) => {
        SafeLogger.warn(`EntryFormAbility updateForm failed: code=${err.code}`);
      });
    } catch (err) {
      const bizErr = err as BusinessError;
      SafeLogger.warn(`EntryFormAbility updateForm threw: code=${bizErr.code}`);
    }
  }
}
