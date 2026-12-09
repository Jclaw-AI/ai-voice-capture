import { colors, radius } from './brand/tokens'

export const customTheme = {
  token: {
    colorPrimary: colors.brand,
    colorInfo: colors.blue,
    borderRadius: radius.md,
    fontSize: 14,
    colorBgLayout: colors.bg,
    wireframe: false,
  },
  components: {
    Layout: { headerBg: colors.surface, siderBg: colors.surface, bodyBg: colors.surface2 },
    Menu: {
      itemSelectedBg: colors.brandSoft,
      itemSelectedColor: colors.brand,
      itemBorderRadius: 8,
      itemHeight: 44,
    },
    Card: { borderRadiusLG: radius.lg },
    Button: { borderRadius: 8, controlHeight: 36 },
    Table: { borderRadiusLG: radius.md, headerBg: colors.surface2 },
  },
}
