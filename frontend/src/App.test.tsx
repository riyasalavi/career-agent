import '@testing-library/jest-dom'
import { render, screen } from '@testing-library/react'
import App from './App'

test('renders Career Agent heading', () => {
  render(<App />)
  expect(screen.getByRole('heading', { name: /career agent/i })).toBeInTheDocument()
})
