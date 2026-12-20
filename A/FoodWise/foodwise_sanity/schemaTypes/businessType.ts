import { defineField, defineType } from 'sanity'

export const businessType = defineType({
  name: 'business',
  title: 'Business',
  type: 'document',

  fields: [
    defineField({
      name: 'demoSeed',
      type: 'string',
      hidden: true,
      readOnly: true,
      description: 'Identifies fictional sample records for repeatable demo imports.',
    }),
    defineField({
      name: 'name',
      title: 'Business Name',
      type: 'string',
      validation: (Rule) => Rule.required().min(1),
    }),

    defineField({
      name: 'description',
      title: 'Description',
      type: 'text',
    }),

    defineField({
      name: 'address',
      title: 'Address',
      type: 'string',
      validation: (Rule) => Rule.required(),
    }),

    defineField({
      name: 'contactInfo',
      title: 'Contact Information',
      type: 'string',
    }),
  ],

  preview: {
    select: {
      title: 'name',
      subtitle: 'address',
    },
  },
})
