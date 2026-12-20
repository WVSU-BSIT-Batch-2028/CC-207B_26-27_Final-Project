import { defineField, defineType } from 'sanity'

export const languageType = defineType({
  name: 'language',
  title: 'Language',
  type: 'document',

  fields: [
    defineField({
      name: 'title',
      title: 'Language Name',
      type: 'string',
      validation: (Rule) => Rule.required(),
    }),

    defineField({
      name: 'code',
      title: 'Language Code',
      type: 'string',
      description: 'Use a unique language code, such as en, fil, es, or ja.',
      validation: (Rule) => Rule.required().min(2),
    }),

    defineField({
      name: 'isEnabled',
      title: 'Enabled',
      type: 'boolean',
      initialValue: true,
      validation: (Rule) => Rule.required(),
    }),
  ],

  preview: {
    select: {
      title: 'title',
      subtitle: 'code',
    },
  },
})