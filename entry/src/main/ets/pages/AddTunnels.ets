/**
 * AddTunnels page - create a tunnel by pasting a config or importing a
 * .conf file picked through the system file picker.
 * Ported from AddTunnelsSheet.kt + TunnelImporter.kt (file-import half).
 */

import { picker, fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { AmneziaApp } from '../AmneziaApp';
import { Config } from '../config/Config';
import { ErrorMessages } from '../util/ErrorMessages';
import { AppLog } from '../util/AppLog';
import { isTunnelNameInvalid } from '../backend/Backend';
import { PageHeader, PrimaryButton, CARD_RADIUS } from '../components/ThemeChrome';

const TAG = 'AmneziaWG/AddTunnels';

@Entry
@Component
struct AddTunnels {
  @State configText: string = '';
  @State tunnelName: string = '';
  @State errorMessage: string = '';
  @State private importing: boolean = false;
  private disposed: boolean = false;

  aboutToDisappear(): void {
    this.disposed = true;
  }

  /**
   * Open the system document picker and read the chosen file.
   * Only .conf files are supported for now (.zip bundles later).
   */
  private async importFromFile(): Promise<void> {
    if (this.importing) return;
    this.importing = true;
    this.errorMessage = '';
    try {
      const documentPicker = new picker.DocumentViewPicker();
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['.conf'];
      const result = await documentPicker.select(options);
      if (this.disposed || result === null || result.length === 0) return;
      const uri: string = result[0];

      const file: fileIo.File = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      let buffer: ArrayBuffer;
      let bytesRead: number;
      try {
        const stat: fileIo.Stat = await fileIo.stat(file.fd);
        buffer = new ArrayBuffer(stat.size);
        bytesRead = await fileIo.read(file.fd, buffer);
      } finally {
        await fileIo.close(file);
      }
      if (this.disposed) return;

      const decoder = util.TextDecoder.create('utf-8');
      const text: string = decoder.decodeToString(new Uint8Array(buffer, 0, bytesRead));

      // Derive the tunnel name from the file name (strip the .conf suffix).
      let name = uri;
      const slashIndex = name.lastIndexOf('/');
      if (slashIndex >= 0) name = name.substring(slashIndex + 1);
      if (name.toLowerCase().endsWith('.conf')) {
        name = name.substring(0, name.length - '.conf'.length);
      } else {
        this.errorMessage = this.str('import_conf_only', 'File must have a .conf extension');
        return;
      }
      if (name.length === 0) {
        this.errorMessage = this.str('illegal_file_name', 'Illegal file name');
        return;
      }
      this.tunnelName = name;
      this.configText = text;
      await this.createTunnel(name, text);
    } catch (e) {
      if (this.disposed) return;
      const err = e as Error;
      this.errorMessage = ErrorMessages.get(err);
      AppLog.error(TAG, 'File import failed: ' + this.errorMessage);
    } finally {
      if (!this.disposed) this.importing = false;
    }
  }

  private async importConfig(): Promise<void> {
    this.errorMessage = '';
    if (this.configText.trim().length === 0) return;
    let name = this.tunnelName.trim();
    if (name.length === 0) {
      name = 'tunnel' + (Date.now() % 1000);
    }
    if (isTunnelNameInvalid(name)) {
      this.errorMessage = this.str('invalid_tunnel_name', 'Invalid tunnel name');
      return;
    }
    await this.createTunnel(name, this.configText);
  }

  private async createTunnel(name: string, text: string): Promise<void> {
    try {
      const config = Config.parse(text);
      const app = AmneziaApp.getInstance();
      const manager = app.getTunnelManager();
      if (manager !== null) {
        await manager.create(name, config);
        AppLog.info(TAG, 'Imported tunnel "' + name + '"');
        this.getUIContext().getRouter().back();
      }
    } catch (e) {
      const err = e as Error;
      this.errorMessage = ErrorMessages.get(err);
      AppLog.error(TAG, 'Import failed: ' + this.errorMessage);
    }
  }

  /**
   * Resolves a string resource by name (the @Prop subtitle is a plain string,
   * so $r() cannot be passed directly); falls back to `fallback` when the
   * resource bundle is not ready yet.
   */
  private str(name: string, fallback: string): string {
    try {
      const ctx = AmneziaApp.getInstance().getContext();
      if (ctx !== null) {
        return ctx.resourceManager.getStringByNameSync(name);
      }
    } catch {
      // Resource not available yet; use the fallback.
    }
    return fallback;
  }

  build() {
    Column() {
      // Title bar
      PageHeader({
        title: $r('app.string.add_tunnel'),
        subtitle: this.str('add_tunnels_subtitle', 'Import a file or paste a configuration'),
        onBack: () => {
          this.getUIContext().getRouter().back();
        }
      })

      Scroll() {
        Column({ space: 16 }) {
          // Import from file
          PrimaryButton({
            label: $r('app.string.import_tunnel'),
            onClickAction: () => {
              this.importFromFile();
            }
          })

          // Divider with the "or" label
          Row() {
            Divider()
              .color($r('app.color.divider'))
              .layoutWeight(1)

            Text($r('app.string.or_paste_config'))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .margin({ left: 12, right: 12 })

            Divider()
              .color($r('app.color.divider'))
              .layoutWeight(1)
          }
          .width('100%')

          // Tunnel name
          Column() {
            Text($r('app.string.tunnel_name'))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .margin({ bottom: 4 })

            TextInput({
              text: this.tunnelName,
              placeholder: 'tunnel1'
            })
              .width('100%')
              .height(48)
              .fontSize(16)
              .backgroundColor($r('app.color.surface'))
              .borderRadius(12)
              .placeholderColor($r('app.color.text_hint'))
              .caretColor($r('app.color.primary'))
              .onChange((value: string) => {
                this.tunnelName = value;
              })
          }
          .width('100%')
          .padding(14)
          .borderRadius(CARD_RADIUS)
          .backgroundColor($r('app.color.surface'))

          // Config text area
          Column() {
            Text($r('app.string.import_config'))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .margin({ bottom: 6 })

            TextArea({
              text: this.configText,
              placeholder: '[Interface]\nPrivateKey = ...\nAddress = ...\n\n[Peer]\nPublicKey = ...\nEndpoint = ...\nAllowedIPs = 0.0.0.0/0, ::/0'
            })
              .width('100%')
              .height(300)
              .fontSize(13)
              .fontFamily('monospace')
              .backgroundColor($r('app.color.surface_alt'))
              .borderRadius(10)
              .placeholderColor($r('app.color.text_hint'))
              .caretColor($r('app.color.primary'))
              .onChange((value: string) => {
                this.configText = value;
              })
          }
          .width('100%')
          .padding(14)
          .borderRadius(CARD_RADIUS)
          .backgroundColor($r('app.color.surface'))

          // Import button
          PrimaryButton({
            label: $r('app.string.import_config'),
            isEnabled: this.configText.trim().length > 0,
            onClickAction: () => {
              this.importConfig();
            }
          })

          // Error message
          if (this.errorMessage.length > 0) {
            Row() {
              Text(this.errorMessage)
                .fontSize(13)
                .fontColor($r('app.color.danger'))
                .layoutWeight(1)
            }
            .width('100%')
            .padding(12)
            .borderRadius(CARD_RADIUS)
            .backgroundColor($r('app.color.surface'))
          }
        }
        .width('100%')
        .padding(16)
        .enabled(!this.importing)
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.background'))
  }
}
