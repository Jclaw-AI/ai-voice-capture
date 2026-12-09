import React from 'react'
import ReactDOM from 'react-dom/client'
import './i18n'
import LocaleProvider from './components/LocaleProvider'
import App from './App'
import 'antd/dist/reset.css'
import './brand/tokens.css'

ReactDOM.createRoot(document.getElementById('root')).render(
  <React.StrictMode>
    <LocaleProvider>
      <App />
    </LocaleProvider>
  </React.StrictMode>
)
