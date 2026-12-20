import {defineConfig} from 'sanity'
import {structureTool} from 'sanity/structure'
import {visionTool} from '@sanity/vision'
import {schemaTypes} from './schemaTypes'
import { documentInternationalization } from '@sanity/document-internationalization'

export default defineConfig({
  name: 'default',
  title: 'FoodWise',

  projectId: 'qc02mkxm',
  dataset: 'production',

  plugins: [
    structureTool(),
    visionTool(),
    documentInternationalization({
      supportedLanguages: (client) =>
        client.fetch(
          `*[_type == "language" && isEnabled == true] | order(title asc) {
            "id": code,
            title
          }`
        ),

      schemaTypes: ['foodItem'],
      languageField: 'language',
      apiVersion: '2025-02-19',
      allowCreateMetaDoc: true,
    }),
  ],

  schema: {
    types: schemaTypes,
  },
})
