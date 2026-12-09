import React, { createContext, useContext, useState, useCallback } from 'react'
import { ConfigProvider } from 'antd'
import zhCN from 'antd/locale/zh_CN'
import jaJP from 'antd/locale/ja_JP'
import enUS from 'antd/locale/en_US'
import dayjs from 'dayjs'
import 'dayjs/locale/zh-cn'
import 'dayjs/locale/ja'
import i18n from '../i18n'
import { customTheme } from '../theme'

const ANTD_LOCALES = {
  zh: zhCN,
  ja: jaJP,
  en: enUS,
}

const DAYJS_LOCALES = {
  zh: 'zh-cn',
  ja: 'ja',
  en: 'en',
}

const LangContext = createContext({ lang: 'zh', setLang: () => {} })

export function useLang() {
  return useContext(LangContext)
}

function applyDayjs(lang) {
  dayjs.locale(DAYJS_LOCALES[lang] || 'en')
}

export default function LocaleProvider({ children }) {
  const initial = localStorage.getItem('ihc_lang') || 'zh'
  const [lang, setLangState] = useState(initial)

  // Ensure dayjs reflects the initial language on first render.
  applyDayjs(initial)

  const setLang = useCallback((next) => {
    localStorage.setItem('ihc_lang', next)
    i18n.changeLanguage(next)
    applyDayjs(next)
    setLangState(next)
  }, [])

  return (
    <LangContext.Provider value={{ lang, setLang }}>
      <ConfigProvider locale={ANTD_LOCALES[lang] || enUS} theme={customTheme}>
        {children}
      </ConfigProvider>
    </LangContext.Provider>
  )
}
